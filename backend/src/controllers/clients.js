import { pool } from '../db.js';
import { AppError } from '../errors.js';
import {
  emailAddress,
  integerId,
  optionalIntegerId,
  optionalText,
  requiredText,
} from '../validation.js';

function stateFilter(value) {
  if (value === undefined) return null;
  if (value === 'true') return true;
  if (value === 'false') return false;
  throw new AppError(400, 'estado debe ser true o false.', 'VALIDATION_ERROR');
}

function clientInput(body) {
  const document = requiredText(body.numero_documento, 'numero_documento', 15);
  const documentType = requiredText(body.tipo_documento, 'tipo_documento', 3).toUpperCase();
  if (!['CC', 'CE', 'NIT', 'PAS'].includes(documentType)) {
    throw new AppError(400, 'tipo_documento debe ser CC, CE, NIT o PAS.', 'VALIDATION_ERROR');
  }
  return {
    document,
    documentType,
    name: requiredText(body.nombre_cliente, 'nombre_cliente', 100),
    phone: optionalText(body.telefono, 'telefono', 15),
    email: emailAddress(body.correo, 'correo', 100),
    address: optionalText(body.direccion, 'direccion', 120),
    municipalityId: optionalIntegerId(body.id_municipio, 'id_municipio'),
  };
}

const clientSelect = `
  SELECT c.numero_documento, c.tipo_documento, c.nombre_cliente, c.telefono,
    c.correo, c.direccion, c.id_municipio, c.estado,
    m.nombre_municipio, d.nombre_departamento
  FROM public.clientes c
  LEFT JOIN public.municipios m ON m.id_municipio = c.id_municipio
  LEFT JOIN public.departamentos d ON d.id_departamento = m.id_departamento`;

export async function listClients(req, res) {
  const state = stateFilter(req.query.estado);
  const search = req.query.q ? requiredText(req.query.q, 'q', 120) : null;
  const { rows } = await pool.query(
    `${clientSelect}
     WHERE ($1::boolean IS NULL OR c.estado = $1)
       AND ($2::text IS NULL OR
         concat_ws(' ', c.numero_documento, c.nombre_cliente, c.correo, c.telefono) ILIKE '%' || $2 || '%')
     ORDER BY c.nombre_cliente
     LIMIT 500`,
    [state, search],
  );
  res.json({ clientes: rows });
}

export async function getClient(req, res) {
  const document = requiredText(req.params.numero_documento, 'numero_documento', 15);
  const { rows } = await pool.query(
    `${clientSelect} WHERE c.numero_documento = $1`,
    [document],
  );
  if (!rows[0]) throw new AppError(404, 'Cliente no encontrado.', 'NOT_FOUND');
  res.json({ cliente: rows[0] });
}

export async function createClient(req, res) {
  const client = clientInput(req.body);
  const { rows } = await pool.query(
    `INSERT INTO public.clientes (
      numero_documento, tipo_documento, nombre_cliente, telefono,
      correo, direccion, id_municipio
    ) VALUES ($1, $2, $3, $4, $5, $6, $7)
    RETURNING numero_documento`,
    [
      client.document, client.documentType, client.name, client.phone,
      client.email, client.address, client.municipalityId,
    ],
  );
  const created = await pool.query(
    `${clientSelect} WHERE c.numero_documento = $1`,
    [rows[0].numero_documento],
  );
  res.status(201).json({ cliente: created.rows[0] });
}

export async function updateClient(req, res) {
  const document = requiredText(req.params.numero_documento, 'numero_documento', 15);
  const client = clientInput({ ...req.body, numero_documento: document });
  const { rows } = await pool.query(
    `UPDATE public.clientes SET tipo_documento = $2, nombre_cliente = $3,
      telefono = $4, correo = $5, direccion = $6, id_municipio = $7
     WHERE numero_documento = $1
     RETURNING numero_documento`,
    [
      document, client.documentType, client.name, client.phone,
      client.email, client.address, client.municipalityId,
    ],
  );
  if (!rows[0]) throw new AppError(404, 'Cliente no encontrado.', 'NOT_FOUND');
  const updated = await pool.query(`${clientSelect} WHERE c.numero_documento = $1`, [document]);
  res.json({ cliente: updated.rows[0] });
}

export async function setClientStatus(req, res) {
  const document = requiredText(req.params.numero_documento, 'numero_documento', 15);
  if (typeof req.body.estado !== 'boolean') {
    throw new AppError(400, 'estado debe ser booleano.', 'VALIDATION_ERROR');
  }
  const { rows } = await pool.query(
    `UPDATE public.clientes SET estado = $2
     WHERE numero_documento = $1
     RETURNING numero_documento, tipo_documento, nombre_cliente, estado`,
    [document, req.body.estado],
  );
  if (!rows[0]) throw new AppError(404, 'Cliente no encontrado.', 'NOT_FOUND');
  res.json({ cliente: rows[0] });
}
