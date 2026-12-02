import { createHash, randomInt, randomBytes, timingSafeEqual } from 'node:crypto';
import jwt from 'jsonwebtoken';
import nodemailer from 'nodemailer';
import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { emailAddress, integerId, optionalText, requiredText } from '../validation.js';

const publicUserFields = `u.id_usuario, u.id_rol, u.nombre, u.apellido,
  u.correo, u.telefono, r.nombre_rol AS rol`;

function hash(value) {
  return createHash('sha256').update(value).digest('hex');
}

function safeHashEquals(left, right) {
  if (typeof left !== 'string' || typeof right !== 'string' || left.length !== right.length) {
    return false;
  }
  return timingSafeEqual(Buffer.from(left, 'hex'), Buffer.from(right, 'hex'));
}

function passwordValue(value, field = 'contrasenia') {
  if (typeof value !== 'string' || value.length < 8 || value.length > 255) {
    throw new AppError(400, `${field} debe tener entre 8 y 255 caracteres.`, 'VALIDATION_ERROR');
  }
  return value;
}

function resetMailer() {
  const host = process.env.SMTP_HOST;
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASSWORD;
  const from = process.env.SMTP_FROM || user;
  if (!host || !user || !pass || !from) {
    throw new AppError(503, 'El servicio de correo no está configurado.', 'MAIL_NOT_CONFIGURED');
  }
  const port = Number(process.env.SMTP_PORT || 587);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new AppError(503, 'La configuración SMTP no es válida.', 'MAIL_NOT_CONFIGURED');
  }
  return nodemailer.createTransport({
    host,
    port,
    secure: process.env.SMTP_SECURE === 'true' || port === 465,
    auth: { user, pass },
  });
}

export async function login(req, res) {
  const email = requiredText(req.body.correo ?? req.body.email, 'correo', 40).toLowerCase();
  const password = req.body.contrasenia ?? req.body.password;
  if (typeof password !== 'string' || password.length === 0 || password.length > 255) {
    throw new AppError(400, 'contrasenia es obligatoria (máximo 255 caracteres).', 'VALIDATION_ERROR');
  }

  const { rows } = await pool.query(
    `SELECT u.id_usuario, u.id_rol, u.nombre, u.apellido, u.correo, u.telefono,
      u.contrasenia, r.nombre_rol
     FROM public.usuarios u
     JOIN public.roles r ON r.id_rol = u.id_rol
     WHERE LOWER(u.correo) = $1 AND u.estado = true AND r.estado = true`,
    [email],
  );

  const user = rows[0];
  if (!user || user.contrasenia !== password) {
    throw new AppError(401, 'Correo o contraseña incorrectos.', 'INVALID_CREDENTIALS');
  }

  const token = jwt.sign(
    {
      sub: String(user.id_usuario),
      correo: user.correo,
      nombre: user.nombre,
      rol: user.nombre_rol,
    },
    process.env.JWT_SECRET,
    { expiresIn: process.env.JWT_EXPIRES_IN || '12h' },
  );

  return res.json({
    token,
    usuario: {
      id_usuario: user.id_usuario,
      nombre: user.nombre,
      apellido: user.apellido,
      correo: user.correo,
      telefono: user.telefono,
      id_rol: user.id_rol,
      rol: user.nombre_rol,
    },
  });
}

export async function register(req, res) {
  const name = requiredText(req.body.nombre, 'nombre', 25);
  const surname = requiredText(req.body.apellido, 'apellido', 25);
  const email = emailAddress(req.body.correo, 'correo', 40, true);
  const phone = optionalText(req.body.telefono, 'telefono', 15);
  const password = passwordValue(req.body.contrasenia);
  const { rows: roles } = await pool.query(
    `SELECT id_rol FROM public.roles
     WHERE estado = true AND
       (LOWER(nombre_rol) LIKE '%vendedor%' OR LOWER(nombre_rol) LIKE '%mostrador%')
     ORDER BY CASE
       WHEN LOWER(nombre_rol) = 'vendedor de mostrador' THEN 0
       WHEN LOWER(nombre_rol) LIKE '%vendedor%' THEN 1
       ELSE 2
     END
     LIMIT 1`,
  );
  if (!roles[0]) {
    throw new AppError(503, 'No hay un rol activo de vendedor para el registro.', 'REGISTRATION_UNAVAILABLE');
  }
  const { rows } = await pool.query(
    `INSERT INTO public.usuarios
      (id_rol, nombre, apellido, correo, telefono, contrasenia)
     VALUES ($1, $2, $3, $4, $5, $6)
     RETURNING id_usuario`,
    [roles[0].id_rol, name, surname, email, phone, password],
  );
  res.status(201).json({
    message: 'Cuenta creada. Ya puedes iniciar sesión.',
    usuario: { id_usuario: rows[0].id_usuario, correo: email },
  });
}

export async function getCurrentUser(req, res) {
  const id = integerId(req.user.sub, 'id_usuario');
  const { rows } = await pool.query(
    `SELECT ${publicUserFields}
     FROM public.usuarios u
     JOIN public.roles r ON r.id_rol = u.id_rol
     WHERE u.id_usuario = $1 AND u.estado = true AND r.estado = true`,
    [id],
  );
  if (!rows[0]) throw new AppError(404, 'Usuario no encontrado o inactivo.', 'NOT_FOUND');
  res.json({ usuario: rows[0] });
}

export async function updateCurrentUser(req, res) {
  const id = integerId(req.user.sub, 'id_usuario');
  const name = requiredText(req.body.nombre, 'nombre', 25);
  const surname = requiredText(req.body.apellido, 'apellido', 25);
  const email = emailAddress(req.body.correo, 'correo', 40, true);
  const phone = optionalText(req.body.telefono, 'telefono', 15);
  const { rows } = await pool.query(
    `UPDATE public.usuarios
     SET nombre = $2, apellido = $3, correo = $4, telefono = $5
     WHERE id_usuario = $1 AND estado = true
     RETURNING id_usuario`,
    [id, name, surname, email, phone],
  );
  if (!rows[0]) throw new AppError(404, 'Usuario no encontrado o inactivo.', 'NOT_FOUND');
  return getCurrentUser(req, res);
}

export async function requestPasswordReset(req, res) {
  const email = emailAddress(req.body.correo, 'correo', 40, true);
  const mailer = resetMailer();
  const { rows } = await pool.query(
    `SELECT u.id_usuario
     FROM public.usuarios u
     JOIN public.roles r ON r.id_rol = u.id_rol
     WHERE LOWER(u.correo) = $1 AND u.estado = true AND r.estado = true`,
    [email],
  );
  if (!rows[0]) {
    return res.json({
      message: 'Si el correo está registrado, recibirás un código de recuperación.',
    });
  }

  const userId = rows[0].id_usuario;
  const { rows: previous } = await pool.query(
    `SELECT solicitado_en > now() - interval '1 minute' AS recently_sent
     FROM public.auth_password_resets WHERE id_usuario = $1`,
    [userId],
  );
  if (previous[0]?.recently_sent) {
    return res.json({
      message: 'Si el correo está registrado, recibirás un código de recuperación.',
    });
  }

  const code = String(randomInt(100000, 1000000));
  await pool.query(
    `INSERT INTO public.auth_password_resets
      (id_usuario, codigo_hash, codigo_expira_en, intentos, reset_token_hash,
       reset_token_expira_en, solicitado_en)
     VALUES ($1, $2, now() + interval '10 minutes', 0, NULL, NULL, now())
     ON CONFLICT (id_usuario) DO UPDATE SET
       codigo_hash = EXCLUDED.codigo_hash,
       codigo_expira_en = EXCLUDED.codigo_expira_en,
       intentos = 0,
       reset_token_hash = NULL,
       reset_token_expira_en = NULL,
       solicitado_en = now()`,
    [userId, hash(code)],
  );

  try {
    await mailer.sendMail({
      from: process.env.SMTP_FROM || process.env.SMTP_USER,
      to: email,
      subject: 'Código para recuperar tu contraseña',
      text: `Tu código de recuperación es ${code}. Vence en 10 minutos. Si no solicitaste este cambio, ignora este mensaje.`,
    });
  } catch (error) {
    await pool.query('DELETE FROM public.auth_password_resets WHERE id_usuario = $1', [userId]);
    console.error('No fue posible enviar el correo de recuperación:', error);
    throw new AppError(503, 'No fue posible enviar el correo de recuperación.', 'MAIL_DELIVERY_FAILED');
  }

  res.json({ message: 'Si el correo está registrado, recibirás un código de recuperación.' });
}

export async function verifyPasswordResetCode(req, res) {
  const email = emailAddress(req.body.correo, 'correo', 40, true);
  const code = requiredText(req.body.codigo, 'codigo', 6);
  if (!/^\d{6}$/.test(code)) {
    throw new AppError(400, 'El código debe tener 6 dígitos.', 'INVALID_RESET_CODE');
  }
  const client = await pool.connect();
  let resetToken;
  let invalidCode = false;
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `SELECT reset.id_usuario, reset.codigo_hash
       FROM public.auth_password_resets reset
       JOIN public.usuarios u ON u.id_usuario = reset.id_usuario
       JOIN public.roles r ON r.id_rol = u.id_rol
       WHERE LOWER(u.correo) = $1 AND reset.codigo_expira_en > now()
         AND reset.intentos < 5 AND u.estado = true AND r.estado = true
       FOR UPDATE OF reset`,
      [email],
    );
    const request = rows[0];
    if (!request || !safeHashEquals(request.codigo_hash.trim(), hash(code))) {
      invalidCode = true;
      if (request) {
        await client.query(
          `UPDATE public.auth_password_resets SET intentos = intentos + 1
           WHERE id_usuario = $1`,
          [request.id_usuario],
        );
      }
    } else {
      resetToken = randomBytes(32).toString('hex');
      await client.query(
        `UPDATE public.auth_password_resets
         SET codigo_hash = NULL, codigo_expira_en = NULL,
             reset_token_hash = $2,
             reset_token_expira_en = now() + interval '10 minutes'
         WHERE id_usuario = $1`,
        [request.id_usuario, hash(resetToken)],
      );
    }
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
  if (invalidCode) {
    throw new AppError(400, 'El código no es válido o venció.', 'INVALID_RESET_CODE');
  }
  res.json({ reset_token: resetToken });
}

export async function resetPassword(req, res) {
  const email = emailAddress(req.body.correo, 'correo', 40, true);
  const resetToken = requiredText(req.body.reset_token, 'reset_token', 128);
  const password = passwordValue(req.body.nueva_contrasenia, 'nueva_contrasenia');
  const client = await pool.connect();
  let userId;
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `UPDATE public.usuarios u
       SET contrasenia = $3
       FROM public.auth_password_resets reset
       WHERE reset.id_usuario = u.id_usuario
         AND LOWER(u.correo) = $1
         AND reset.reset_token_hash = $2
         AND reset.reset_token_expira_en > now()
       RETURNING u.id_usuario`,
      [email, hash(resetToken), password],
    );
    if (!rows[0]) {
      throw new AppError(400, 'La validación de recuperación venció. Solicita un nuevo código.', 'INVALID_RESET_TOKEN');
    }
    userId = rows[0].id_usuario;
    await client.query('DELETE FROM public.auth_password_resets WHERE id_usuario = $1', [userId]);
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
  res.json({ message: 'Contraseña actualizada. Ya puedes iniciar sesión.' });
}