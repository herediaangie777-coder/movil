import { pool } from '../db.js';
import { AppError } from '../errors.js';
import {
  dateOnly,
  fixedScaleNumber,
  integerId,
  optionalText,
} from '../validation.js';

function requestUserId(req) {
  return integerId(req.user?.id_usuario ?? req.user?.sub ?? 1, 'id_usuario');
}

function stateFilter(value) {
  if (value === undefined) return null;
  if (value === 'true') return true;
  if (value === 'false') return false;
  throw new AppError(400, 'estado debe ser true o false.', 'VALIDATION_ERROR');
}

function purchaseItems(value) {
  if (!Array.isArray(value) || value.length === 0 || value.length > 100) {
    throw new AppError(400, 'items debe incluir entre 1 y 100 líneas.', 'VALIDATION_ERROR');
  }
  return value.map((item) => {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      throw new AppError(400, 'Cada línea de compra debe ser un objeto.', 'VALIDATION_ERROR');
    }
    const packaging = item.tipo_empaque;
    if (!['Bulto', 'Caja', 'Bolsa'].includes(packaging)) {
      throw new AppError(400, 'tipo_empaque debe ser Bulto, Caja o Bolsa.', 'VALIDATION_ERROR');
    }
    if (item.es_transformable !== undefined && typeof item.es_transformable !== 'boolean') {
      throw new AppError(400, 'es_transformable debe ser booleano.', 'VALIDATION_ERROR');
    }
    return {
      productId: integerId(item.id_producto, 'id_producto'),
      quantity: fixedScaleNumber(item.cantidad, 'cantidad'),
      unitPrice: fixedScaleNumber(item.precio_unitario, 'precio_unitario', 2, true),
      locationId: integerId(item.id_ubicacion, 'id_ubicacion'),
      expiry: dateOnly(item.fecha_vencimiento, 'fecha_vencimiento'),
      packaging,
      transformable: item.es_transformable ?? false,
    };
  });
}

async function fetchPurchases(queryable, id, state) {
  const { rows } = await queryable.query(
    `SELECT c.id_compra, c.id_proveedor, c.id_usuario, c.fecha_compra,
      c.iva, c.descuento, c.total_compra, c.observaciones, c.estado,
      pr.nombre_proveedor, u.nombre AS usuario_nombre, u.apellido AS usuario_apellido,
      COALESCE(
        json_agg(json_build_object(
          'id_detalle_compra', dc.id_detalle_compra,
          'id_producto', p.id_producto, 'producto', p.presentacion,
          'tipo_producto', p.tipo_producto, 'unidad_medida', dc.unidad_medida,
          'cantidad', dc.cantidad, 'precio_unitario', dc.precio_unitario,
          'id_lote', l.id_lote, 'numero_lote', l.numero_lote,
          'fecha_vencimiento', l.fecha_vencimiento,
          'cantidad_disponible', l.cantidad_disponible,
          'id_ubicacion', l.id_ubicacion, 'tipo_empaque', l.tipo_empaque,
          'es_transformable', l.es_transformable
        ) ORDER BY dc.id_detalle_compra)
        FILTER (WHERE dc.id_detalle_compra IS NOT NULL),
        '[]'::json
      ) AS items
     FROM public.compras c
     JOIN public.proveedores pr ON pr.id_proveedor = c.id_proveedor
     JOIN public.usuarios u ON u.id_usuario = c.id_usuario
     LEFT JOIN public.detalle_compra dc ON dc.id_compra = c.id_compra
     LEFT JOIN public.productos p ON p.id_producto = dc.id_producto
     LEFT JOIN public.lotes l ON l.id_detalle_compra = dc.id_detalle_compra
     WHERE ($1::integer IS NULL OR c.id_compra = $1)
       AND ($2::boolean IS NULL OR c.estado = $2)
     GROUP BY c.id_compra, pr.nombre_proveedor, u.nombre, u.apellido
     ORDER BY c.fecha_compra DESC
     LIMIT 500`,
    [id, state],
  );
  return rows;
}

export async function listPurchases(req, res) {
  const state = stateFilter(req.query.estado);
  const rows = await fetchPurchases(pool, null, state);
  res.json({ compras: rows });
}

export async function getPurchase(req, res) {
  const id = integerId(req.params.id, 'id_compra');
  const rows = await fetchPurchases(pool, id, null);
  if (!rows[0]) throw new AppError(404, 'Compra no encontrada.', 'NOT_FOUND');
  res.json({ compra: rows[0] });
}

export async function createPurchase(req, res) {
  const supplierId = integerId(req.body.id_proveedor, 'id_proveedor');
  const iva = fixedScaleNumber(req.body.iva ?? 0, 'iva', 2, true);
  const discount = fixedScaleNumber(req.body.descuento ?? 0, 'descuento', 2, true);
  const observations = optionalText(req.body.observaciones, 'observaciones', 200);
  const items = purchaseItems(req.body.items);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const supplier = await client.query(
      `SELECT id_proveedor FROM public.proveedores
       WHERE id_proveedor = $1 AND estado = true
       FOR SHARE`,
      [supplierId],
    );
    if (!supplier.rows[0]) {
      throw new AppError(400, 'El proveedor no existe o está inactivo.', 'INVALID_SUPPLIER');
    }

    const purchaseResult = await client.query(
      `INSERT INTO public.compras
        (id_proveedor, id_usuario, iva, descuento, total_compra, observaciones)
       VALUES ($1, $2, $3, $4, 0, $5)
       RETURNING id_compra`,
      [supplierId, requestUserId(req), iva, discount, observations],
    );
    const purchaseId = purchaseResult.rows[0].id_compra;

    for (const [index, item] of items.entries()) {
      const productResult = await client.query(
        `SELECT id_producto, tipo_producto, unidad_medida, estado
         FROM public.productos
         WHERE id_producto = $1
         FOR SHARE`,
        [item.productId],
      );
      const product = productResult.rows[0];
      if (!product || !product.estado) {
        throw new AppError(404, 'Uno de los productos no existe o está inactivo.', 'PRODUCT_NOT_FOUND');
      }
      if (product.tipo_producto !== 'Fresca' || product.unidad_medida !== 'kg') {
        throw new AppError(
          400,
          'Las compras generan lotes de producto Fresca medidos en kg; Congelada se genera desde producción.',
          'INVALID_PURCHASE_PRODUCT',
        );
      }

      const location = await client.query(
        `SELECT id_ubicacion FROM public.ubicaciones
         WHERE id_ubicacion = $1 AND estado = true`,
        [item.locationId],
      );
      if (!location.rows[0]) {
        throw new AppError(400, 'La ubicación no existe o está inactiva.', 'INVALID_LOCATION');
      }
      const expiry = await client.query(
        'SELECT $1::date >= CURRENT_DATE AS valid',
        [item.expiry],
      );
      if (!expiry.rows[0].valid) {
        throw new AppError(400, 'La fecha de vencimiento debe ser hoy o posterior.', 'INVALID_EXPIRY');
      }

      const detail = await client.query(
        `INSERT INTO public.detalle_compra
          (id_compra, id_producto, cantidad, unidad_medida, precio_unitario)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING id_detalle_compra`,
        [purchaseId, item.productId, item.quantity, product.unidad_medida, item.unitPrice],
      );
      await client.query(
        `INSERT INTO public.lotes (
          numero_lote, id_detalle_compra, fecha_vencimiento, tipo_empaque,
          cantidad_disponible, id_ubicacion, es_transformable
        ) VALUES ($1, $2, $3, $4, $5, $6, $7)`,
        [
          `C${purchaseId}-${index + 1}`,
          detail.rows[0].id_detalle_compra,
          item.expiry,
          item.packaging,
          item.quantity,
          item.locationId,
          item.transformable,
        ],
      );
    }

    const totals = await client.query(
      `SELECT COALESCE(SUM(cantidad * precio_unitario), 0)::numeric AS subtotal
       FROM public.detalle_compra WHERE id_compra = $1`,
      [purchaseId],
    );
    const total = await client.query(
      `SELECT $1::numeric > $2::numeric + $3::numeric AS descuento_excesivo,
        round($2::numeric + $3::numeric - $1::numeric, 2) AS total`,
      [discount, totals.rows[0].subtotal, iva],
    );
    if (total.rows[0].descuento_excesivo) {
      throw new AppError(400, 'El descuento no puede superar el subtotal más el IVA.', 'INVALID_DISCOUNT');
    }
    await client.query(
      'UPDATE public.compras SET total_compra = $2 WHERE id_compra = $1',
      [purchaseId, total.rows[0].total],
    );
    const rows = await fetchPurchases(client, purchaseId, null);
    await client.query('COMMIT');
    res.status(201).json({ compra: rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function cancelPurchase(req, res) {
  const id = integerId(req.params.id, 'id_compra');
  const reason = optionalText(
    req.body.observaciones ?? req.body.motivo,
    'observaciones',
    200,
  );
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows: purchaseRows } = await client.query(
      `SELECT id_compra, estado, observaciones
       FROM public.compras WHERE id_compra = $1 FOR UPDATE`,
      [id],
    );
    const purchase = purchaseRows[0];
    if (!purchase) throw new AppError(404, 'Compra no encontrada.', 'NOT_FOUND');
    if (!purchase.estado) {
      throw new AppError(409, 'La compra ya fue anulada.', 'PURCHASE_ALREADY_CANCELLED');
    }

    const detailRows = await client.query(
      `SELECT id_detalle_compra, cantidad
       FROM public.detalle_compra
       WHERE id_compra = $1
       FOR UPDATE`,
      [id],
    );
    if (detailRows.rows.length === 0) {
      throw new AppError(409, 'La compra no tiene líneas para anular.', 'EMPTY_PURCHASE');
    }

    const lots = await client.query(
      `SELECT l.id_lote, l.id_detalle_compra,
        (l.cantidad_disponible = dc.cantidad) AS stock_intacto
       FROM public.lotes l
       JOIN public.detalle_compra dc ON dc.id_detalle_compra = l.id_detalle_compra
       WHERE dc.id_compra = $1
       FOR UPDATE OF l`,
      [id],
    );
    if (
      lots.rows.length !== detailRows.rows.length ||
      lots.rows.some((lot) => !lot.stock_intacto)
    ) {
      throw new AppError(
        409,
        'No se puede anular: falta un lote asociado o parte de su stock ya fue consumido o ajustado.',
        'PURCHASE_STOCK_ALREADY_USED',
      );
    }

    await client.query(
      `UPDATE public.lotes l SET estado = false
       FROM public.detalle_compra dc
       WHERE dc.id_compra = $1 AND dc.id_detalle_compra = l.id_detalle_compra`,
      [id],
    );
    const { rows } = await client.query(
      `UPDATE public.compras
       SET estado = false, observaciones = COALESCE($2, observaciones)
       WHERE id_compra = $1
       RETURNING id_compra, id_proveedor, id_usuario, fecha_compra,
         iva, descuento, total_compra, observaciones, estado`,
      [id, reason],
    );
    await client.query('COMMIT');
    res.json({ compra: rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}
