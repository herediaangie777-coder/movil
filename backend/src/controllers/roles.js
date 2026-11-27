import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { integerId, requiredText } from '../validation.js';

const roleSelect = `
  SELECT r.id_rol, r.nombre_rol, r.estado,
    COALESCE(
      json_agg(json_build_object(
        'id_permiso', p.id_permiso,
        'nombre_permiso', p.nombre_permiso,
        'id_privilegio', v.id_privilegio,
        'nombre_privilegio', v.nombre_privilegio
      ) ORDER BY p.nombre_permiso, v.nombre_privilegio)
      FILTER (WHERE p.id_permiso IS NOT NULL),
      '[]'::json
    ) AS permisos
  FROM public.roles r
  LEFT JOIN public.roles_x_permisos rxp ON rxp.id_rol = r.id_rol
  LEFT JOIN public.permisos p ON p.id_permiso = rxp.id_permiso
  LEFT JOIN public.privilegios v ON v.id_privilegio = rxp.id_privilegio`;

function permissionPairs(value, required = false) {
  if (value === undefined && !required) return null;
  if (!Array.isArray(value)) {
    throw new AppError(400, 'permisos debe ser una lista de permisos y privilegios.', 'VALIDATION_ERROR');
  }
  const unique = new Map();
  for (const pair of value) {
    if (pair === null || typeof pair !== 'object' || Array.isArray(pair)) {
      throw new AppError(400, 'Cada permiso debe incluir id_permiso e id_privilegio.', 'VALIDATION_ERROR');
    }
    const idPermiso = integerId(pair.id_permiso, 'id_permiso');
    const idPrivilegio = integerId(pair.id_privilegio, 'id_privilegio');
    unique.set(`${idPermiso}:${idPrivilegio}`, { idPermiso, idPrivilegio });
  }
  return [...unique.values()];
}

async function replacePermissions(client, roleId, pairs) {
  await client.query('DELETE FROM public.roles_x_permisos WHERE id_rol = $1', [roleId]);
  for (const pair of pairs) {
    const { rows } = await client.query(
      `INSERT INTO public.roles_x_permisos (id_rol, id_permiso, id_privilegio)
       SELECT $1, pp.id_permiso, pp.id_privilegio
       FROM public.permisos_privilegios pp
       WHERE pp.id_permiso = $2 AND pp.id_privilegio = $3
       RETURNING id_permiso`,
      [roleId, pair.idPermiso, pair.idPrivilegio],
    );
    if (!rows[0]) {
      throw new AppError(
        400,
        `La acción ${pair.idPrivilegio} no está habilitada para el permiso ${pair.idPermiso}.`,
        'INVALID_ROLE_PERMISSION',
      );
    }
  }
}

async function fetchRole(queryable, id) {
  const { rows } = await queryable.query(
    `${roleSelect}
     WHERE r.id_rol = $1
     GROUP BY r.id_rol`,
    [id],
  );
  return rows[0];
}

export async function listRoles(req, res) {
  const { rows } = await pool.query(
    `${roleSelect}
     GROUP BY r.id_rol
     ORDER BY r.nombre_rol`,
  );
  res.json({ roles: rows });
}

export async function listAvailablePermissions(req, res) {
  const { rows } = await pool.query(
    `SELECT p.id_permiso, p.nombre_permiso,
      COALESCE(
        json_agg(json_build_object(
          'id_privilegio', v.id_privilegio,
          'nombre_privilegio', v.nombre_privilegio
        ) ORDER BY v.nombre_privilegio)
        FILTER (WHERE v.id_privilegio IS NOT NULL),
        '[]'::json
      ) AS privilegios
     FROM public.permisos p
     LEFT JOIN public.permisos_privilegios pp ON pp.id_permiso = p.id_permiso
     LEFT JOIN public.privilegios v ON v.id_privilegio = pp.id_privilegio
     GROUP BY p.id_permiso
     ORDER BY p.nombre_permiso`,
  );
  res.json({ permisos: rows });
}

export async function getRole(req, res) {
  const id = integerId(req.params.id);
  const role = await fetchRole(pool, id);
  if (!role) throw new AppError(404, 'Rol no encontrado.', 'NOT_FOUND');
  res.json({ rol: role });
}

export async function createRole(req, res) {
  const name = requiredText(req.body.nombre_rol, 'nombre_rol', 30);
  const pairs = permissionPairs(req.body.permisos, true);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `INSERT INTO public.roles (nombre_rol) VALUES ($1) RETURNING id_rol`,
      [name],
    );
    await replacePermissions(client, rows[0].id_rol, pairs);
    const role = await fetchRole(client, rows[0].id_rol);
    await client.query('COMMIT');
    res.status(201).json({ rol: role });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function updateRole(req, res) {
  const id = integerId(req.params.id);
  const name = requiredText(req.body.nombre_rol, 'nombre_rol', 30);
  const pairs = permissionPairs(req.body.permisos);
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `UPDATE public.roles SET nombre_rol = $2
       WHERE id_rol = $1 RETURNING id_rol`,
      [id, name],
    );
    if (!rows[0]) throw new AppError(404, 'Rol no encontrado.', 'NOT_FOUND');
    if (pairs !== null) await replacePermissions(client, id, pairs);
    const role = await fetchRole(client, id);
    await client.query('COMMIT');
    res.json({ rol: role });
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

export async function setRoleStatus(req, res) {
  const id = integerId(req.params.id);
  if (typeof req.body.estado !== 'boolean') {
    throw new AppError(400, 'estado debe ser booleano.', 'VALIDATION_ERROR');
  }
  const { rows } = await pool.query(
    `UPDATE public.roles SET estado = $2
     WHERE id_rol = $1 RETURNING id_rol, nombre_rol, estado`,
    [id, req.body.estado],
  );
  if (!rows[0]) throw new AppError(404, 'Rol no encontrado.', 'NOT_FOUND');
  res.json({ rol: rows[0] });
}
