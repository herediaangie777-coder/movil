import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { integerId, positiveNumber, productRules, requiredText } from '../validation.js';

function productInput(body) {
  const { tipo, unidad, peso } = productRules(body);
  const idCategoria = integerId(body.id_categoria, 'id_categoria');
  const presentacion = requiredText(body.presentacion, 'presentacion', 40);
  const precioCompra = positiveNumber(body.precio_compra ?? 0, 'precio_compra', true);
  const precioDetal = positiveNumber(body.precio_venta_detal ?? 0, 'precio_venta_detal', true);
  const precioMayorista = positiveNumber(body.precio_venta_mayorista ?? 0, 'precio_venta_mayorista', true);
  const stockMinimo = positiveNumber(body.stock_minimo ?? 0, 'stock_minimo', true);

  return [
    idCategoria, tipo, presentacion, unidad, peso,
    precioCompra, precioDetal, precioMayorista, stockMinimo,
  ];
}

async function ensureActiveCategory(id) {
  const { rows } = await pool.query(
    'SELECT id_categoria FROM public.categorias WHERE id_categoria = $1 AND estado = true',
    [id],
  );
  if (!rows[0]) {
    throw new AppError(400, 'La categoría no existe o está inactiva.', 'INVALID_CATEGORY');
  }
}

export async function listProducts(req, res) {
  const { rows } = await pool.query(
    `SELECT p.*, c.nombre_categoria, s.stock_vendible, s.stock_vencido,
      s.stock_bajo
     FROM public.productos p
     JOIN public.categorias c ON c.id_categoria = p.id_categoria
     JOIN public.v_stock_producto s ON s.id_producto = p.id_producto
     WHERE p.estado = true
     ORDER BY c.nombre_categoria, p.tipo_producto, p.presentacion`,
  );
  res.json({ productos: rows });
}

export async function createProduct(req, res) {
  const values = productInput(req.body);
  await ensureActiveCategory(values[0]);
  const { rows } = await pool.query(
    `INSERT INTO public.productos (
      id_categoria, tipo_producto, presentacion, unidad_medida,
      peso_unidad_kg, precio_compra, precio_venta_detal,
      precio_venta_mayorista, stock_minimo
    ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
    RETURNING *`,
    values,
  );
  res.status(201).json({ producto: rows[0] });
}

export async function updateProduct(req, res) {
  const id = integerId(req.params.id);
  const values = productInput(req.body);
  await ensureActiveCategory(values[0]);
  const { rows } = await pool.query(
    `UPDATE public.productos SET
      id_categoria = $2, tipo_producto = $3, presentacion = $4,
      unidad_medida = $5, peso_unidad_kg = $6, precio_compra = $7,
      precio_venta_detal = $8, precio_venta_mayorista = $9,
      stock_minimo = $10
     WHERE id_producto = $1 AND estado = true
     RETURNING *`,
    [id, ...values],
  );
  if (!rows[0]) throw new AppError(404, 'Producto no encontrado.', 'NOT_FOUND');
  res.json({ producto: rows[0] });
}

export async function deactivateProduct(req, res) {
  const id = integerId(req.params.id);
  const { rows } = await pool.query(
    `UPDATE public.productos SET estado = false
     WHERE id_producto = $1 AND estado = true
     RETURNING id_producto`,
    [id],
  );
  if (!rows[0]) throw new AppError(404, 'Producto no encontrado.', 'NOT_FOUND');
  res.status(204).end();
}
