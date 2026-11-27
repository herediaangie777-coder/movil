import { pool } from '../db.js';

export async function getDashboard(req, res) {
  const [stock, alerts] = await Promise.all([
    pool.query(
      `SELECT kinds.tipo_producto, kinds.unidad_medida,
        COALESCE(SUM(s.stock_vendible), 0)::numeric AS stock_vendible,
        COALESCE(bool_or(s.stock_bajo), false) AS stock_bajo
       FROM (VALUES ('Fresca', 'kg'), ('Congelada', 'bolsa'))
         AS kinds(tipo_producto, unidad_medida)
       LEFT JOIN public.productos p
         ON p.tipo_producto = kinds.tipo_producto AND p.estado = true
       LEFT JOIN public.v_stock_producto s ON s.id_producto = p.id_producto
       GROUP BY kinds.tipo_producto, kinds.unidad_medida
       ORDER BY kinds.tipo_producto`,
    ),
    pool.query(
      `SELECT vl.id_lote, vl.id_producto, vl.numero_lote,
        vl.cantidad_disponible, vl.fecha_vencimiento, p.tipo_producto,
        p.unidad_medida, p.presentacion, c.nombre_categoria, u.nombre_ubicacion,
        (vl.fecha_vencimiento - CURRENT_DATE) AS dias_restantes
       FROM public.v_lotes vl
       JOIN public.productos p ON p.id_producto = vl.id_producto
       JOIN public.categorias c ON c.id_categoria = p.id_categoria
       JOIN public.ubicaciones u ON u.id_ubicacion = vl.id_ubicacion
       WHERE vl.estado = true AND p.estado = true
         AND vl.cantidad_disponible > 0
         AND vl.fecha_vencimiento BETWEEN CURRENT_DATE AND CURRENT_DATE + 2
       ORDER BY vl.fecha_vencimiento, p.presentacion`,
    ),
  ]);
  res.json({
    stock: stock.rows,
    alertas_vencimiento: alerts.rows,
    fecha: new Date().toISOString(),
  });
}
