import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { integerId, positiveNumber, requiredText } from '../validation.js';

function saleQuantity(value) {
  const quantity = positiveNumber(value, 'cantidad');
  if (Math.abs(quantity * 100 - Math.round(quantity * 100)) > 1e-8) {
    throw new AppError(400, 'cantidad admite máximo 2 decimales.', 'VALIDATION_ERROR');
  }
  return quantity;
}

export async function listSales(req, res) {
  const { rows } = await pool.query(
    `SELECT v.id_venta, v.numero_documento, v.id_usuario, v.tipo_venta,
      v.fecha_venta, v.iva, v.descuento_total, v.total_pagar,
      CASE WHEN v.estado THEN 'Registrada' ELSE 'Anulada' END AS estado,
      v.motivo_anulacion,
      COALESCE(
        json_agg(json_build_object(
          'id_detalle_venta', dv.id_detalle_venta,
          'id_producto', p.id_producto, 'producto', p.presentacion,
          'tipo_producto', p.tipo_producto, 'unidad_medida', dv.unidad_medida,
          'cantidad', dv.cantidad, 'precio_unitario', dv.precio_unitario,
          'id_lote', dv.id_lote, 'numero_lote', l.numero_lote
        )) FILTER (WHERE dv.id_detalle_venta IS NOT NULL),
        '[]'::json
      ) AS items
     FROM public.ventas v
     LEFT JOIN public.detalle_venta dv ON dv.id_venta = v.id_venta
     LEFT JOIN public.productos p ON p.id_producto = dv.id_producto
     LEFT JOIN public.lotes l ON l.id_lote = dv.id_lote
     GROUP BY v.id_venta ORDER BY v.fecha_venta DESC
     LIMIT 200`,
  );
  res.json({ ventas: rows });
}

export async function createSale(req, res) {
  const body = req.body;
  const document = requiredText(body.numero_documento, 'numero_documento', 15);
  const saleType = requiredText(body.tipo_venta, 'tipo_venta', 10);
  if (!['Detal', 'Mayorista'].includes(saleType)) {
    throw new AppError(400, 'tipo_venta debe ser Detal o Mayorista.', 'VALIDATION_ERROR');
  }
  const iva = positiveNumber(body.iva ?? 0, 'iva', true);
  const discount = positiveNumber(body.descuento_total ?? 0, 'descuento_total', true);
  if (!Array.isArray(body.items) || body.items.length === 0) {
    throw new AppError(400, 'La venta requiere al menos un producto.', 'VALIDATION_ERROR');
  }
  const items = body.items.map((item) => {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      throw new AppError(400, 'Cada elemento de items debe ser un objeto.', 'VALIDATION_ERROR');
    }
    return {
      productId: integerId(item.id_producto, 'id_producto'),
      quantity: saleQuantity(item.cantidad),
      lotId: item.id_lote == null ? null : integerId(item.id_lote, 'id_lote'),
    };
  });

  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const saleResult = await client.query(
      `INSERT INTO public.ventas (
        numero_documento, id_usuario, tipo_venta, iva, descuento_total, total_pagar
      ) VALUES ($1, $2, $3, $4, $5, 0)
      RETURNING id_venta`,
      [document, req.user.sub, saleType, iva, discount],
    );
    const saleId = saleResult.rows[0].id_venta;

    for (const item of items) {
      const productResult = await client.query(
        `SELECT id_producto, tipo_producto, unidad_medida,
          precio_venta_detal, precio_venta_mayorista
         FROM public.productos
         WHERE id_producto = $1 AND estado = true
         FOR SHARE`,
        [item.productId],
      );
      const product = productResult.rows[0];
      if (!product) {
        throw new AppError(404, 'Producto no encontrado o inactivo.', 'PRODUCT_NOT_FOUND');
      }

      const unitPrice = saleType === 'Detal'
        ? product.precio_venta_detal
        : product.precio_venta_mayorista;
      const lotFilter = item.lotId == null ? '' : ' AND l.id_lote = $2';
      const lotParams = item.lotId == null
        ? [item.productId]
        : [item.productId, item.lotId];
      const lots = await client.query(
        `SELECT l.id_lote, l.cantidad_disponible
         FROM public.lotes l
         JOIN public.v_lotes vl ON vl.id_lote = l.id_lote
         WHERE vl.id_producto = $1 AND l.estado = true
           AND l.fecha_vencimiento >= CURRENT_DATE
           AND l.cantidad_disponible > 0${lotFilter}
         ORDER BY l.fecha_vencimiento, l.id_lote
         FOR UPDATE OF l`,
        lotParams,
      );

      let remaining = item.quantity;
      for (const lot of lots.rows) {
        if (remaining <= 0) break;
        const allocated = Math.min(remaining, Number(lot.cantidad_disponible));
        if (allocated <= 0) continue;
        await client.query(
          `UPDATE public.lotes
           SET cantidad_disponible = cantidad_disponible - $2
           WHERE id_lote = $1`,
          [lot.id_lote, allocated],
        );
        await client.query(
          `INSERT INTO public.detalle_venta (
            id_venta, id_producto, id_lote, cantidad, unidad_medida, precio_unitario
          ) VALUES ($1, $2, $3, $4, $5, $6)`,
          [saleId, item.productId, lot.id_lote, allocated, product.unidad_medida, unitPrice],
        );
        remaining = Number((remaining - allocated).toFixed(2));
      }
      if (remaining > 0) {
        throw new AppError(
          409,
          item.lotId == null
            ? 'Stock insuficiente para uno o más productos.'
            : 'El lote seleccionado no tiene stock suficiente o no pertenece al producto.',
          'INSUFFICIENT_STOCK',
        );
      }
    }

    const total = await client.query(
      `SELECT COALESCE(SUM(cantidad * precio_unitario), 0)::numeric AS subtotal
       FROM public.detalle_venta WHERE id_venta = $1`,
      [saleId],
    );
    if (Number(total.rows[0].subtotal) + iva < discount) {
      throw new AppError(400, 'El descuento no puede superar el subtotal más el IVA.', 'INVALID_DISCOUNT');
    }
    const updated = await client.query(
      `UPDATE public.ventas SET total_pagar = round($2::numeric + iva - descuento_total, 2)
       WHERE id_venta = $1 RETURNING *`,
      [saleId, total.rows[0].subtotal],
    );
    await client.query('COMMIT');
    res.status(201).json({ venta: updated.rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function cancelSale(req, res) {
  const id = integerId(req.params.id);
  const reason = requiredText(req.body.motivo_anulacion, 'motivo_anulacion', 200);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const sale = await client.query(
      `SELECT id_venta, estado FROM public.ventas WHERE id_venta = $1 FOR UPDATE`,
      [id],
    );
    if (!sale.rows[0]) throw new AppError(404, 'Venta no encontrada.', 'NOT_FOUND');
    if (!sale.rows[0].estado) {
      throw new AppError(409, 'La venta ya fue anulada.', 'SALE_ALREADY_CANCELLED');
    }

    await client.query(
      `UPDATE public.lotes l
       SET cantidad_disponible = l.cantidad_disponible + d.cantidad
       FROM (
         SELECT id_lote, SUM(cantidad) AS cantidad
         FROM public.detalle_venta
         WHERE id_venta = $1
         GROUP BY id_lote
       ) d
       WHERE l.id_lote = d.id_lote`,
      [id],
    );
    const { rows } = await client.query(
      `UPDATE public.ventas
       SET estado = false, motivo_anulacion = $2
       WHERE id_venta = $1
       RETURNING id_venta, numero_documento, id_usuario, tipo_venta,
         fecha_venta, iva, descuento_total, total_pagar,
         estado, motivo_anulacion`,
      [id, reason],
    );
    await client.query('COMMIT');
    res.json({ venta: rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}
