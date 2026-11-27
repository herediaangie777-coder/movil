import jwt from 'jsonwebtoken';
import { AppError } from '../errors.js';

function isLoopbackAddress(address) {
  return ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(address);
}

export function requireAuth(req, res, next) {
  if (
    process.env.NODE_ENV === 'development' &&
    process.env.AUTH_BYPASS_LOCAL === 'true' &&
    isLoopbackAddress(req.socket.remoteAddress)
  ) {
    req.user = { sub: '1', id_usuario: 1, rol: 'Administrador' };
    return next();
  }

  const authorization = req.headers.authorization;
  if (!authorization?.startsWith('Bearer ')) {
    return next(new AppError(401, 'Autenticación requerida.', 'UNAUTHORIZED'));
  }

  try {
    req.user = jwt.verify(authorization.slice(7), process.env.JWT_SECRET);
    return next();
  } catch {
    return next(new AppError(401, 'Token inválido o vencido.', 'INVALID_TOKEN'));
  }
}
