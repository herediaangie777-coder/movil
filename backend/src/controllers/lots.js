import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { integerId, positiveNumber } from '../validation.js';

export async function listLots(req, res) {
  const productId = req.query.id_producto
    ? integerId(req.query.id_producto, 'id_producto')
    : null;
  const { rows } = await pool.query(
    `SELECT vl.id_lote, vl.id_producto, vl.numero_lote, vl.id_detalle_compra,
      vl.id_detalle_produccion, vl.fecha_ingreso, vl.fecha_vencimiento,
      vl.tipo_empaque, vl.cantidad_disponible, vl.id_ubicacion,
      vl.es_transformable, vl.estado, p.tipo_producto, p.unidad_medida,
      p.presentacion, u.nombre_ubicacion
     FROM public.v_lotes vl
     JOIN public.productos p ON p.id_producto = vl.id_producto
     JOIN public.ubicaciones u ON u.id_ubicacion = vl.id_ubicacion
     WHERE ($1::integer IS NULL OR vl.id_producto = $1)
     ORDER BY vl.fecha_vencimiento, vl.id_lote`,
    [productId],
  );
  res.json({ lotes: rows });
}

export async function updateLotQuantity(req, res) {
  const id = integerId(req.params.id);
  const quantity = positiveNumber(req.body.cantidad_disponible, 'cantidad_disponible', true);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `SELECT id_lote FROM public.lotes WHERE id_lote = $1 FOR UPDATE`,
      [id],
    );
    if (!rows[0]) throw new AppError(404, 'Lote no encontrado.', 'NOT_FOUND');
    const updated = await client.query(
      `UPDATE public.lotes SET cantidad_disponible = $2
       WHERE id_lote = $1 RETURNING *`,
      [id, quantity],
    );
    await client.query('COMMIT');
    res.json({ lote: updated.rows[0] });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}
