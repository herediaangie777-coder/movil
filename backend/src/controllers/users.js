import { pool } from '../db.js';
import { AppError } from '../errors.js';
import {
  emailAddress,
  integerId,
  optionalText,
  requiredText,
} from '../validation.js';

const userSelect = `
  SELECT u.id_usuario, u.id_rol, u.nombre, u.apellido, u.correo,
    u.telefono, u.estado, r.nombre_rol
  FROM public.usuarios u
  JOIN public.roles r ON r.id_rol = u.id_rol`;

function stateFilter(value) {
  if (value === undefined) return null;
  if (value === 'true') return true;
  if (value === 'false') return false;
  throw new AppError(400, 'estado debe ser true o false.', 'VALIDATION_ERROR');
}

function userInput(body, includePassword = false) {
  const roleId = integerId(body.id_rol, 'id_rol');
  const name = requiredText(body.nombre, 'nombre', 25);
  const surname = requiredText(body.apellido, 'apellido', 25);
  const email = emailAddress(body.correo, 'correo', 40, true);
  const phone = optionalText(body.telefono, 'telefono', 15);
  let password = null;
  if (includePassword || body.contrasenia !== undefined) {
    if (
      typeof body.contrasenia !== 'string' ||
      body.contrasenia.length === 0 ||
      body.contrasenia.length > 255
    ) {
      throw new AppError(400, 'contrasenia es obligatoria (máximo 255 caracteres).', 'VALIDATION_ERROR');
    }
    password = body.contrasenia;
  }
  return { roleId, name, surname, email, phone, password };
}

async function ensureActiveRole(roleId) {
  const { rows } = await pool.query(
    'SELECT id_rol FROM public.roles WHERE id_rol = $1 AND estado = true',
    [roleId],
  );
  if (!rows[0]) throw new AppError(400, 'El rol no existe o está inactivo.', 'INVALID_ROLE');
}

export async function listUsers(req, res) {
  const state = stateFilter(req.query.estado);
  const search = req.query.q ? requiredText(req.query.q, 'q', 100) : null;
  const { rows } = await pool.query(
    `${userSelect}
     WHERE ($1::boolean IS NULL OR u.estado = $1)
       AND ($2::text IS NULL OR
         concat_ws(' ', u.nombre, u.apellido, u.correo, u.telefono) ILIKE '%' || $2 || '%')
     ORDER BY u.apellido, u.nombre
     LIMIT 500`,
    [state, search],
  );
  res.json({ usuarios: rows });
}

export async function getUser(req, res) {
  const id = integerId(req.params.id);
  const { rows } = await pool.query(`${userSelect} WHERE u.id_usuario = $1`, [id]);
  if (!rows[0]) throw new AppError(404, 'Usuario no encontrado.', 'NOT_FOUND');
  res.json({ usuario: rows[0] });
}

export async function createUser(req, res) {
  const user = userInput(req.body, true);
  await ensureActiveRole(user.roleId);
  const { rows } = await pool.query(
    `INSERT INTO public.usuarios
      (id_rol, nombre, apellido, correo, telefono, contrasenia)
     VALUES ($1, $2, $3, $4, $5, $6)
     RETURNING id_usuario`,
    [user.roleId, user.name, user.surname, user.email, user.phone, user.password],
  );
  const created = await pool.query(`${userSelect} WHERE u.id_usuario = $1`, [rows[0].id_usuario]);
  res.status(201).json({ usuario: created.rows[0] });
}

export async function updateUser(req, res) {
  const id = integerId(req.params.id);
  const user = userInput(req.body);
  await ensureActiveRole(user.roleId);
  const { rows } = await pool.query(
    `UPDATE public.usuarios SET id_rol = $2, nombre = $3, apellido = $4,
       correo = $5, telefono = $6,
       contrasenia = COALESCE($7, contrasenia)
     WHERE id_usuario = $1
     RETURNING id_usuario`,
    [id, user.roleId, user.name, user.surname, user.email, user.phone, user.password],
  );
  if (!rows[0]) throw new AppError(404, 'Usuario no encontrado.', 'NOT_FOUND');
  const updated = await pool.query(`${userSelect} WHERE u.id_usuario = $1`, [id]);
  res.json({ usuario: updated.rows[0] });
}

export async function setUserStatus(req, res) {
  const id = integerId(req.params.id);
  if (typeof req.body.estado !== 'boolean') {
    throw new AppError(400, 'estado debe ser booleano.', 'VALIDATION_ERROR');
  }
  const { rows } = await pool.query(
    `UPDATE public.usuarios SET estado = $2
     WHERE id_usuario = $1
     RETURNING id_usuario, id_rol, nombre, apellido, correo, telefono, estado`,
    [id, req.body.estado],
  );
  if (!rows[0]) throw new AppError(404, 'Usuario no encontrado.', 'NOT_FOUND');
  res.json({ usuario: rows[0] });
}
