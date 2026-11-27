import jwt from 'jsonwebtoken';
import { pool } from '../db.js';
import { AppError } from '../errors.js';
import { requiredText } from '../validation.js';

export async function login(req, res) {
  const email = requiredText(req.body.correo ?? req.body.email, 'correo', 40).toLowerCase();
  const password = req.body.contrasenia ?? req.body.password;
  if (typeof password !== 'string' || password.length === 0 || password.length > 255) {
    throw new AppError(400, 'contrasenia es obligatoria (máximo 255 caracteres).', 'VALIDATION_ERROR');
  }

  const { rows } = await pool.query(
    `SELECT u.id_usuario, u.nombre, u.apellido, u.correo, u.contrasenia,
      u.id_rol, r.nombre_rol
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
      rol: user.nombre_rol,
    },
  });
}