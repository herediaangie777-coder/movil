import { pool } from '../db.js';
import { AppError } from '../errors.js';
import {
  fixedScaleNumber,
  integerId,
  optionalText,
  requiredText,
  dateOnly,
} from '../validation.js';

const allowedStates = ['En proceso', 'Finalizada', 'Anulada'];

function stateFilter(value) {
  if (value === undefined) return null;
  if (!allowedStates.includes(value)) {
    throw new AppError(400, 'estado debe ser En proceso, Finalizada o Anulada.', 'VALIDATION_ERROR');
  }
  return value;
}

function requestUserId(req) {
  return integerId(req.user?.id_usuario ?? req.user?.sub ?? 1, 'id_usuario');
}

async function fetchProduction(queryable, id) {
  const { rows } = await queryable.query(
    `SELECT pr.id_produccion, pr.id_usuario, pr.id_lote_origen,
      pr.fecha_produccion, pr.cantidad_a_procesar, pr.merma, pr.estado,
      pr.fecha_finalizacion, pr.observaciones,
      lo.numero_lote AS numero_lote_origen,
      po.id_producto AS id_producto_origen, po.presentacion AS producto_origen,
      u.nombre AS usuario_nombre, u.apellido AS usuario_apellido,
      COALESCE(
        json_agg(json_build_object(
          'id_detalle_produccion', dp.id_detalle_produccion,
          'id_producto', p.id_producto, 'producto', p.presentacion,
          'peso_unidad_kg', p.peso_unidad_kg,
          'cantidad_obtenida', dp.cantidad_obtenida,
          'unidad_medida', dp.unidad_medida,
          'id_lote', lp.id_lote, 'numero_lote', lp.numero_lote,
          'fecha_vencimiento', lp.fecha_vencimiento,
          'id_ubicacion', lp.id_ubicacion
        ) ORDER BY dp.id_detalle_produccion)
        FILTER (WHERE dp.id_detalle_produccion IS NOT NULL),
        '[]'::json
      ) AS productos_obtenidos
     FROM public.produccion pr
     JOIN public.lotes lo ON lo.id_lote = pr.id_lote_origen
     JOIN public.v_lotes vlo ON vlo.id_lote = lo.id_lote
     JOIN public.productos po ON po.id_producto = vlo.id_producto
     JOIN public.usuarios u ON u.id_usuario = pr.id_usuario
     LEFT JOIN public.detalle_produccion dp ON dp.id_produccion = pr.id_produccion
     LEFT JOIN public.productos p ON p.id_producto = dp.id_producto
     LEFT JOIN public.lotes lp ON lp.id_detalle_produccion = dp.id_detalle_produccion
     WHERE ($1::integer IS NULL OR pr.id_produccion = $1)
     GROUP BY pr.id_produccion, lo.numero_lote, po.id_producto,
       po.presentacion, u.nombre, u.apellido
     ORDER BY pr.fecha_produccion DESC
     LIMIT 500`,
    [id],
  );
  return rows;
}

export async function listProduction(req, res) {
  const state = stateFilter(req.query.estado);
  const { rows } = await pool.query(
    `SELECT pr.id_produccion, pr.id_usuario, pr.id_lote_origen,
      pr.fecha_produccion, pr.cantidad_a_procesar, pr.merma, pr.estado,
      pr.fecha_finalizacion, pr.observaciones,
      lo.numero_lote AS numero_lote_origen,
      po.id_producto AS id_producto_origen, po.presentacion AS producto_origen,
      u.nombre AS usuario_nombre, u.apellido AS usuario_apellido,
      COALESCE(
        json_agg(json_build_object(
          'id_detalle_produccion', dp.id_detalle_produccion,
          'id_producto', p.id_producto, 'producto', p.presentacion,
          'peso_unidad_kg', p.peso_unidad_kg,
          'cantidad_obtenida', dp.cantidad_obtenida,
          'unidad_medida', dp.unidad_medida,
          'id_lote', lp.id_lote, 'numero_lote', lp.numero_lote,
          'fecha_vencimiento', lp.fecha_vencimiento,
          'id_ubicacion', lp.id_ubicacion
        ) ORDER BY dp.id_detalle_produccion)
        FILTER (WHERE dp.id_detalle_produccion IS NOT NULL),
        '[]'::json
      ) AS productos_obtenidos
     FROM public.produccion pr
     JOIN public.lotes lo ON lo.id_lote = pr.id_lote_origen
     JOIN public.v_lotes vlo ON vlo.id_lote = lo.id_lote
     JOIN public.productos po ON po.id_producto = vlo.id_producto
     JOIN public.usuarios u ON u.id_usuario = pr.id_usuario
     LEFT JOIN public.detalle_produccion dp ON dp.id_produccion = pr.id_produccion
     LEFT JOIN public.productos p ON p.id_producto = dp.id_producto
     LEFT JOIN public.lotes lp ON lp.id_detalle_produccion = dp.id_detalle_produccion
     WHERE ($1::varchar IS NULL OR pr.estado = $1)
     GROUP BY pr.id_produccion, lo.numero_lote, po.id_producto,
       po.presentacion, u.nombre, u.apellido
     ORDER BY pr.fecha_produccion DESC
     LIMIT 500`,
    [state],
  );
  res.json({ producciones: rows });
}

export async function getProduction(req, res) {
  const id = integerId(req.params.id, 'id_produccion');
  const rows = await fetchProduction(pool, id);
  if (!rows[0]) throw new AppError(404, 'Producción no encontrada.', 'NOT_FOUND');
  res.json({ produccion: rows[0] });
}

export async function createProduction(req, res) {
  const originLotId = integerId(req.body.id_lote_origen, 'id_lote_origen');
  const quantity = fixedScaleNumber(req.body.cantidad_a_procesar, 'cantidad_a_procesar');
  const waste = req.body.merma === undefined
    ? 0
    : fixedScaleNumber(req.body.merma, 'merma', 2, true);
  if (waste >= quantity) {
    throw new AppError(400, 'La merma debe ser menor que los kilos procesados.', 'INVALID_WASTE');
  }
  const productionDate = req.body.fecha_produccion === undefined
    ? null
    : dateOnly(req.body.fecha_produccion, 'fecha_produccion');
  const observations = optionalText(req.body.observaciones, 'observaciones', 200);
  // Estimate the frozen output as processed input minus the expected waste.
  const estimatedFrozenQuantity = Number((quantity - waste).toFixed(2));
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const origin = await client.query(
      `SELECT l.id_lote, l.cantidad_disponible, l.fecha_vencimiento,
        l.es_transformable, l.estado, p.tipo_producto, p.estado AS producto_activo,
        (l.fecha_vencimiento >= CURRENT_DATE) AS vigente
       FROM public.lotes l
       JOIN public.v_lotes vl ON vl.id_lote = l.id_lote
       JOIN public.productos p ON p.id_producto = vl.id_producto
       WHERE l.id_lote = $1
       FOR UPDATE OF l`,
      [originLotId],
    );
    const lot = origin.rows[0];
    if (!lot) throw new AppError(404, 'Lote de origen no encontrado.', 'NOT_FOUND');
    if (!lot.estado || !lot.producto_activo || lot.tipo_producto !== 'Fresca' || !lot.es_transformable) {
      throw new AppError(409, 'El lote debe estar activo y ser de fresa fresca transformable.', 'INVALID_ORIGIN_LOT');
    }
    if (!lot.vigente) {
      throw new AppError(409, 'No se puede procesar un lote vencido.', 'EXPIRED_ORIGIN_LOT');
    }
    if (Number(lot.cantidad_disponible) < quantity) {
      throw new AppError(409, 'Stock insuficiente en el lote de origen.', 'INSUFFICIENT_STOCK');
    }

    const inserted = await client.query(
      `INSERT INTO public.produccion
        (id_usuario, id_lote_origen, fecha_produccion,
         cantidad_a_procesar, merma, observaciones,
         cantidad_estimada_congelada)
       VALUES ($1, $2, COALESCE($3::date, CURRENT_DATE), $4, $5, $6, $7)
       RETURNING id_produccion`,
      [requestUserId(req), originLotId, productionDate, quantity, waste, observations, estimatedFrozenQuantity],
    );
    const id = inserted.rows[0].id_produccion;
    await client.query(
      `UPDATE public.lotes
       SET cantidad_disponible = cantidad_disponible - $2
       WHERE id_lote = $1`,
      [originLotId, quantity],
    );
    const rows = await fetchProduction(client, id);
    await client.query('COMMIT');
    res.status(201).json({ produccion: rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function updateProduction(req, res) {
  const id = integerId(req.params.id, 'id_produccion');
  const originLotId = integerId(req.body.id_lote_origen, 'id_lote_origen');
  const quantity = fixedScaleNumber(req.body.cantidad_a_procesar, 'cantidad_a_procesar');
  const waste = fixedScaleNumber(req.body.merma ?? 0, 'merma', 2, true);
  if (waste >= quantity) {
    throw new AppError(400, 'La merma debe ser menor que los kilos procesados.', 'INVALID_WASTE');
  }
  const productionDate = dateOnly(req.body.fecha_produccion, 'fecha_produccion');
  const observations = optionalText(req.body.observaciones, 'observaciones', 200);
  const estimatedFrozenQuantity = Number((quantity - waste).toFixed(2));
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows: productionRows } = await client.query(
      `SELECT id_produccion, id_lote_origen, cantidad_a_procesar, estado
       FROM public.produccion WHERE id_produccion = $1 FOR UPDATE`,
      [id],
    );
    const production = productionRows[0];
    if (!production) throw new AppError(404, 'Producción no encontrada.', 'NOT_FOUND');
    if (production.estado !== 'En proceso') {
      throw new AppError(409, 'Solo se puede editar una producción en proceso.', 'INVALID_PRODUCTION_STATE');
    }
    const { rows: outputRows } = await client.query(
      `SELECT COALESCE(SUM(dp.cantidad_obtenida * p.peso_unidad_kg), 0)::numeric AS kg_obtenidos
       FROM public.detalle_produccion dp
       JOIN public.productos p ON p.id_producto = dp.id_producto
       WHERE dp.id_produccion = $1`,
      [id],
    );
    if (Number(outputRows[0].kg_obtenidos) > quantity) {
      throw new AppError(
        409,
        'La cantidad procesada no puede ser menor que los kg ya obtenidos.',
        'OUTPUT_EXCEEDS_INPUT',
      );
    }

    const previousLotId = Number(production.id_lote_origen);
    const lotIds = [...new Set([previousLotId, originLotId])].sort((a, b) => a - b);
    const { rows: lots } = await client.query(
      `SELECT l.id_lote, l.cantidad_disponible, l.fecha_vencimiento,
        l.es_transformable, l.estado, p.tipo_producto,
        p.estado AS producto_activo,
        (l.fecha_vencimiento >= CURRENT_DATE) AS vigente
       FROM public.lotes l
       JOIN public.v_lotes vl ON vl.id_lote = l.id_lote
       JOIN public.productos p ON p.id_producto = vl.id_producto
       WHERE l.id_lote = ANY($1::integer[])
       ORDER BY l.id_lote
       FOR UPDATE OF l`,
      [lotIds],
    );
    const previousLot = lots.find((lot) => Number(lot.id_lote) === previousLotId);
    const nextLot = lots.find((lot) => Number(lot.id_lote) === originLotId);
    if (!previousLot || !nextLot) {
      throw new AppError(404, 'Lote de origen no encontrado.', 'NOT_FOUND');
    }
    if (!nextLot.estado || !nextLot.producto_activo ||
        nextLot.tipo_producto !== 'Fresca' || !nextLot.es_transformable) {
      throw new AppError(409, 'El lote debe estar activo y ser de fresa fresca transformable.', 'INVALID_ORIGIN_LOT');
    }
    if (!nextLot.vigente) {
      throw new AppError(409, 'No se puede procesar un lote vencido.', 'EXPIRED_ORIGIN_LOT');
    }
    const available = Number(nextLot.cantidad_disponible) +
      (originLotId === previousLotId ? Number(production.cantidad_a_procesar) : 0);
    if (available < quantity) {
      throw new AppError(409, 'Stock insuficiente en el lote de origen.', 'INSUFFICIENT_STOCK');
    }

    if (originLotId === previousLotId) {
      await client.query(
        `UPDATE public.lotes
         SET cantidad_disponible = cantidad_disponible + $2 - $3
         WHERE id_lote = $1`,
        [originLotId, production.cantidad_a_procesar, quantity],
      );
    } else {
      await client.query(
        `UPDATE public.lotes
         SET cantidad_disponible = cantidad_disponible + $2
         WHERE id_lote = $1`,
        [previousLotId, production.cantidad_a_procesar],
      );
      await client.query(
        `UPDATE public.lotes SET cantidad_disponible = cantidad_disponible - $2
         WHERE id_lote = $1`,
        [originLotId, quantity],
      );
    }
    await client.query(
      `UPDATE public.produccion
       SET id_lote_origen = $2, fecha_produccion = $3::date,
         cantidad_a_procesar = $4, merma = $5, observaciones = $6,
         cantidad_estimada_congelada = $7
       WHERE id_produccion = $1`,
      [id, originLotId, productionDate, quantity, waste, observations, estimatedFrozenQuantity],
    );
    const result = await fetchProduction(client, id);
    await client.query('COMMIT');
    res.json({ produccion: result[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

function finalizationItems(value) {
  if (!Array.isArray(value) || value.length === 0 || value.length > 100) {
    throw new AppError(400, 'productos_obtenidos debe incluir entre 1 y 100 productos.', 'VALIDATION_ERROR');
  }
  const productIds = new Set();
  return value.map((item) => {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      throw new AppError(400, 'Cada producto obtenido debe ser un objeto.', 'VALIDATION_ERROR');
    }
    const productId = integerId(item.id_producto, 'id_producto');
    if (productIds.has(productId)) {
      throw new AppError(400, 'No repitas productos en productos_obtenidos.', 'DUPLICATE_PRODUCT');
    }
    productIds.add(productId);
    return {
      productId,
      quantity: fixedScaleNumber(item.cantidad_obtenida, 'cantidad_obtenida'),
      locationId: integerId(item.id_ubicacion, 'id_ubicacion'),
      expiry: dateOnly(item.fecha_vencimiento, 'fecha_vencimiento'),
    };
  });
}

function productionDetailInput(value) {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    throw new AppError(400, 'El detalle de producción debe ser un objeto.', 'VALIDATION_ERROR');
  }
  return {
    productId: integerId(value.id_producto, 'id_producto'),
    quantity: fixedScaleNumber(value.cantidad_obtenida, 'cantidad_obtenida'),
    locationId: integerId(value.id_ubicacion, 'id_ubicacion'),
    expiry: dateOnly(value.fecha_vencimiento, 'fecha_vencimiento'),
  };
}

export async function addProductionDetail(req, res) {
  const id = integerId(req.params.id, 'id_produccion');
  const item = productionDetailInput(req.body);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows: productionRows } = await client.query(
      `SELECT id_produccion, cantidad_a_procesar, estado
       FROM public.produccion
       WHERE id_produccion = $1
       FOR UPDATE`,
      [id],
    );
    const production = productionRows[0];
    if (!production) throw new AppError(404, 'Producción no encontrada.', 'NOT_FOUND');
    if (production.estado !== 'En proceso') {
      throw new AppError(409, 'Solo se pueden agregar detalles a una producción en proceso.', 'INVALID_PRODUCTION_STATE');
    }

    const { rows: productRows } = await client.query(
      `SELECT id_producto, tipo_producto, unidad_medida, peso_unidad_kg, estado
       FROM public.productos
       WHERE id_producto = $1
       FOR SHARE`,
      [item.productId],
    );
    const product = productRows[0];
    if (!product || !product.estado) {
      throw new AppError(404, 'El producto obtenido no existe o está inactivo.', 'PRODUCT_NOT_FOUND');
    }
    if (product.tipo_producto !== 'Congelada' ||
        product.unidad_medida !== 'bolsa' ||
        Number(product.peso_unidad_kg) <= 0) {
      throw new AppError(400, 'La producción solo puede generar productos Congelada en bolsa.', 'INVALID_OUTPUT_PRODUCT');
    }

    const { rows: locationRows } = await client.query(
      `SELECT id_ubicacion FROM public.ubicaciones
       WHERE id_ubicacion = $1 AND estado = true`,
      [item.locationId],
    );
    if (!locationRows[0]) {
      throw new AppError(400, 'La ubicación no existe o está inactiva.', 'INVALID_LOCATION');
    }

    const expiryCheck = await client.query(
      'SELECT $1::date >= CURRENT_DATE AS valid',
      [item.expiry],
    );
    if (!expiryCheck.rows[0].valid) {
      throw new AppError(400, 'La fecha de vencimiento debe ser hoy o posterior.', 'INVALID_EXPIRY');
    }

    const { rows: totals } = await client.query(
      `SELECT COALESCE(SUM(dp.cantidad_obtenida * p.peso_unidad_kg), 0)::numeric AS kg_obtenidos,
        COUNT(*)::integer AS cantidad_detalles
       FROM public.detalle_produccion dp
       JOIN public.productos p ON p.id_producto = dp.id_producto
       WHERE dp.id_produccion = $1`,
      [id],
    );
    const currentKg = Number(totals[0].kg_obtenidos);
    if (Number(totals[0].cantidad_detalles) >= 100) {
      throw new AppError(400, 'La producción no puede tener más de 100 detalles.', 'DETAIL_LIMIT_REACHED');
    }
    if (currentKg + Number(item.quantity) * Number(product.peso_unidad_kg) >
        Number(production.cantidad_a_procesar)) {
      throw new AppError(400, 'El peso total producido supera los kg procesados.', 'OUTPUT_EXCEEDS_INPUT');
    }

    const detail = await client.query(
      `INSERT INTO public.detalle_produccion
        (id_produccion, id_producto, cantidad_obtenida, unidad_medida)
       VALUES ($1, $2, $3, 'bolsa')
       RETURNING id_detalle_produccion`,
      [id, item.productId, item.quantity],
    );
    const lotNumber = `P${id}-${Number(totals[0].cantidad_detalles) + 1}`;
    await client.query(
      `INSERT INTO public.lotes (
        numero_lote, id_detalle_produccion, fecha_vencimiento,
        tipo_empaque, cantidad_disponible, id_ubicacion, es_transformable, estado
      ) VALUES ($1, $2, $3, 'Bolsa', $4, $5, false, false)`,
      [lotNumber, detail.rows[0].id_detalle_produccion, item.expiry, item.quantity, item.locationId],
    );

    const result = await fetchProduction(client, id);
    await client.query('COMMIT');
    res.status(201).json({ produccion: result[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function finalizeProduction(req, res) {
  const id = integerId(req.params.id, 'id_produccion');
  const items = req.body?.productos_obtenidos === undefined
    ? []
    : finalizationItems(req.body.productos_obtenidos);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows: productionRows } = await client.query(
      `SELECT id_produccion, cantidad_a_procesar, estado
       FROM public.produccion
       WHERE id_produccion = $1
       FOR UPDATE`,
      [id],
    );
    const production = productionRows[0];
    if (!production) throw new AppError(404, 'Producción no encontrada.', 'NOT_FOUND');
    if (production.estado !== 'En proceso') {
      throw new AppError(409, 'Solo se puede finalizar una producción en proceso.', 'INVALID_PRODUCTION_STATE');
    }

    const { rows: existingDetails } = await client.query(
      `SELECT COUNT(*)::integer AS cantidad
       FROM public.detalle_produccion
       WHERE id_produccion = $1`,
      [id],
    );
    if (Number(existingDetails[0].cantidad) + items.length > 100) {
      throw new AppError(400, 'La producción no puede tener más de 100 detalles.', 'DETAIL_LIMIT_REACHED');
    }
    for (const [index, item] of items.entries()) {
      const { rows: productRows } = await client.query(
        `SELECT id_producto, tipo_producto, unidad_medida, peso_unidad_kg, estado
         FROM public.productos WHERE id_producto = $1 FOR SHARE`,
        [item.productId],
      );
      const product = productRows[0];
      if (!product || !product.estado) {
        throw new AppError(404, 'Uno de los productos obtenidos no existe o está inactivo.', 'PRODUCT_NOT_FOUND');
      }
      if (product.tipo_producto !== 'Congelada' ||
          product.unidad_medida !== 'bolsa' ||
          Number(product.peso_unidad_kg) <= 0) {
        throw new AppError(400, 'La producción solo puede generar productos Congelada en bolsa.', 'INVALID_OUTPUT_PRODUCT');
      }

      const { rows: locationRows } = await client.query(
        `SELECT id_ubicacion FROM public.ubicaciones
         WHERE id_ubicacion = $1 AND estado = true`,
        [item.locationId],
      );
      if (!locationRows[0]) {
        throw new AppError(400, 'La ubicación no existe o está inactiva.', 'INVALID_LOCATION');
      }

      const expiryCheck = await client.query(
        'SELECT $1::date >= CURRENT_DATE AS valid',
        [item.expiry],
      );
      if (!expiryCheck.rows[0].valid) {
        throw new AppError(400, 'La fecha de vencimiento debe ser hoy o posterior.', 'INVALID_EXPIRY');
      }

      const detail = await client.query(
        `INSERT INTO public.detalle_produccion
          (id_produccion, id_producto, cantidad_obtenida, unidad_medida)
         VALUES ($1, $2, $3, 'bolsa')
         RETURNING id_detalle_produccion`,
        [id, item.productId, item.quantity],
      );
      await client.query(
        `INSERT INTO public.lotes (
          numero_lote, id_detalle_produccion, fecha_vencimiento,
          tipo_empaque, cantidad_disponible, id_ubicacion, es_transformable,
          estado
        ) VALUES ($1, $2, $3, 'Bolsa', $4, $5, false, false)`,
        [`P${id}-${Number(existingDetails[0].cantidad) + index + 1}`, detail.rows[0].id_detalle_produccion, item.expiry, item.quantity, item.locationId],
      );
    }

    const output = await client.query(
      `SELECT COALESCE(SUM(dp.cantidad_obtenida * p.peso_unidad_kg), 0)::numeric AS kg_obtenidos,
        COUNT(*) FILTER (WHERE p.estado = false)::integer AS productos_inactivos
       FROM public.detalle_produccion dp
       JOIN public.productos p ON p.id_producto = dp.id_producto
       WHERE dp.id_produccion = $1`,
      [id],
    );
    if (Number(output.rows[0].productos_inactivos) > 0) {
      throw new AppError(409, 'Reactiva los productos obtenidos antes de finalizar.', 'OUTPUT_PRODUCT_INACTIVE');
    }
    if (Number(output.rows[0].kg_obtenidos) <= 0) {
      throw new AppError(400, 'Agrega al menos un detalle antes de finalizar la producción.', 'PRODUCTION_OUTPUT_REQUIRED');
    }
    const calculation = await client.query(
      `SELECT $1::numeric < $2::numeric AS excede,
        round($1::numeric - $2::numeric, 2) AS merma`,
      [production.cantidad_a_procesar, output.rows[0].kg_obtenidos],
    );
    if (calculation.rows[0].excede) {
      throw new AppError(400, 'El peso total producido supera los kg procesados.', 'OUTPUT_EXCEEDS_INPUT');
    }

    await client.query(
      `UPDATE public.lotes l
       SET estado = true
       FROM public.detalle_produccion dp
       WHERE dp.id_produccion = $1
         AND l.id_detalle_produccion = dp.id_detalle_produccion`,
      [id],
    );
    await client.query(
      `UPDATE public.produccion
       SET merma = $2, estado = 'Finalizada', fecha_finalizacion = LOCALTIMESTAMP
       WHERE id_produccion = $1`,
      [id, calculation.rows[0].merma],
    );
    const result = await fetchProduction(client, id);
    await client.query('COMMIT');
    res.json({ produccion: result[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function cancelProduction(req, res) {
  const id = integerId(req.params.id, 'id_produccion');
  const observations = optionalText(req.body.observaciones, 'observaciones', 200);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `SELECT id_produccion, id_lote_origen, cantidad_a_procesar, estado, observaciones
       FROM public.produccion
       WHERE id_produccion = $1
       FOR UPDATE`,
      [id],
    );
    const production = rows[0];
    if (!production) throw new AppError(404, 'Producción no encontrada.', 'NOT_FOUND');
    if (production.estado !== 'En proceso') {
      throw new AppError(409, 'Solo se puede anular una producción que siga en proceso.', 'INVALID_PRODUCTION_STATE');
    }

    await client.query(
      `UPDATE public.lotes
       SET cantidad_disponible = cantidad_disponible + $2
       WHERE id_lote = $1`,
      [production.id_lote_origen, production.cantidad_a_procesar],
    );
    const updated = await client.query(
      `UPDATE public.produccion
       SET estado = 'Anulada', observaciones = COALESCE($2, observaciones)
       WHERE id_produccion = $1
       RETURNING id_produccion, estado, observaciones`,
      [id, observations],
    );
    await client.query('COMMIT');
    res.json({ produccion: updated.rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}
