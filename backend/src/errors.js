export class AppError extends Error {
  constructor(status, message, code = 'REQUEST_ERROR') {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function asyncHandler(handler) {
  return (req, res, next) => Promise.resolve(handler(req, res, next)).catch(next);
}

export function errorHandler(error, req, res, next) {
  if (res.headersSent) return next(error);

  if (error.type === 'entity.parse.failed') {
    return res.status(400).json({
      error: { code: 'INVALID_JSON', message: 'El cuerpo de la solicitud no contiene JSON válido.' },
    });
  }

  if (error instanceof AppError) {
    return res.status(error.status).json({
      error: { code: error.code, message: error.message },
    });
  }

  if (error.code === '23505') {
    return res.status(409).json({
      error: { code: 'CONFLICT', message: 'El registro ya existe.' },
    });
  }

  if (error.code === '23503') {
    return res.status(400).json({
      error: { code: 'INVALID_REFERENCE', message: 'La referencia indicada no existe.' },
    });
  }

  if (error.code === '23514' || error.code === '23502' || error.code === '22003') {
    return res.status(400).json({
      error: { code: 'BUSINESS_RULE_VIOLATION', message: 'Los datos no cumplen las reglas del negocio.' },
    });
  }

  if (error.code === '22P02' || error.code === '22001' || error.code === '22007' || error.code === '22008') {
    return res.status(400).json({
      error: { code: 'VALIDATION_ERROR', message: 'Uno o más datos tienen un formato inválido.' },
    });
  }

  console.error('Error no controlado:', error);
  return res.status(500).json({
    error: { code: 'INTERNAL_ERROR', message: 'Ocurrió un error interno.' },
  });
}
