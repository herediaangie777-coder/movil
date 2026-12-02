import { pool } from '../db.js';

export async function listLocations(req, res) {
  const { rows } = await pool.query(
    `SELECT id_ubicacion, nombre_ubicacion
     FROM public.ubicaciones
     WHERE estado = true
     ORDER BY nombre_ubicacion`,
  );
  res.json({ ubicaciones: rows });
}
