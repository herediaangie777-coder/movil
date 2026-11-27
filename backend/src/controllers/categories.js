import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { integerId, requiredText } from '../validation.js';

function stateFilter(value) {
  if (value === undefined) return null;
  if (value === 'true') return true;
  if (value === 'false') return false;
  throw new AppError(400, 'estado debe ser true o false.', 'VALIDATION_ERROR');
}

const categorySelect = `
  SELECT c.id_categoria, c.nombre_categoria, c.estado,
    COUNT(p.id_producto)::integer AS productos_asociados
  FROM public.categorias c
  LEFT JOIN public.productos p ON p.id_categoria = c.id_categoria`;

export async function listCategories(req, res) {
  const state = stateFilter(req.query.estado);
  const { rows } = await pool.query(
    `${categorySelect}
     WHERE ($1::boolean IS NULL OR c.estado = $1)
     GROUP BY c.id_categoria
     ORDER BY c.nombre_categoria
     LIMIT 500`,
    [state],
  );
  res.json({ categorias: rows });
}

export async function getCategory(req, res) {
  const id = integerId(req.params.id, 'id_categoria');
  const { rows } = await pool.query(
    `${categorySelect}
     WHERE c.id_categoria = $1
     GROUP BY c.id_categoria`,
    [id],
  );
  if (!rows[0]) throw new AppError(404, 'Categoría no encontrada.', 'NOT_FOUND');
  res.json({ categoria: rows[0] });
}

export async function createCategory(req, res) {
  const name = requiredText(req.body.nombre_categoria, 'nombre_categoria', 20);
  const { rows } = await pool.query(
    `INSERT INTO public.categorias (nombre_categoria)
     VALUES ($1)
     RETURNING id_categoria, nombre_categoria, estado`,
    [name],
  );
  res.status(201).json({
    categoria: { ...rows[0], productos_asociados: 0 },
  });
}

export async function updateCategory(req, res) {
  const id = integerId(req.params.id, 'id_categoria');
  const name = requiredText(req.body.nombre_categoria, 'nombre_categoria', 20);
  const { rows } = await pool.query(
    `UPDATE public.categorias SET nombre_categoria = $2
     WHERE id_categoria = $1
     RETURNING id_categoria`,
    [id, name],
  );
  if (!rows[0]) throw new AppError(404, 'Categoría no encontrada.', 'NOT_FOUND');
  const updated = await pool.query(
    `${categorySelect}
     WHERE c.id_categoria = $1
     GROUP BY c.id_categoria`,
    [id],
  );
  res.json({ categoria: updated.rows[0] });
}

export async function setCategoryStatus(req, res) {
  const id = integerId(req.params.id, 'id_categoria');
  if (typeof req.body.estado !== 'boolean') {
    throw new AppError(400, 'estado debe ser booleano.', 'VALIDATION_ERROR');
  }
  const { rows } = await pool.query(
    `UPDATE public.categorias SET estado = $2
     WHERE id_categoria = $1
     RETURNING id_categoria, nombre_categoria, estado`,
    [id, req.body.estado],
  );
  if (!rows[0]) throw new AppError(404, 'Categoría no encontrada.', 'NOT_FOUND');
  res.json({ categoria: rows[0] });
}
