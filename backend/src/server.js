import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import routes, { publicRoutes } from './routes.js';
import { errorHandler } from './errors.js';
import { pool } from './db.js';
import { ensureAuthSchema } from './auth-schema.js';

if (!process.env.DATABASE_URL || !process.env.JWT_SECRET) {
  throw new Error('Configura DATABASE_URL y JWT_SECRET en el entorno del servidor.');
}

if (process.env.NODE_ENV === 'production') {
  if (process.env.JWT_SECRET.length < 32) {
    throw new Error('En producción, JWT_SECRET debe tener al menos 32 caracteres aleatorios.');
  }
  if (process.env.AUTH_BYPASS_LOCAL === 'true') {
    throw new Error('AUTH_BYPASS_LOCAL debe estar desactivado en producción.');
  }
}

const app = express();
app.use(helmet());
const corsOrigin = process.env.CORS_ORIGIN || '*';
app.use(cors({
  origin: corsOrigin === '*' ? '*' : corsOrigin.split(','),
}));
app.use(express.json({ limit: '1mb' }));
app.use((req, res, next) => {
  if (
    ['POST', 'PUT', 'PATCH'].includes(req.method) &&
    (req.body === null || typeof req.body !== 'object' || Array.isArray(req.body))
  ) {
    return res.status(400).json({
      error: { code: 'INVALID_BODY', message: 'El cuerpo de la solicitud debe ser un objeto JSON.' },
    });
  }
  return next();
});
app.use('/api', publicRoutes);
app.use('/api', routes);
app.use((req, res) => res.status(404).json({
  error: { code: 'NOT_FOUND', message: 'Ruta no encontrada.' },
}));
app.use(errorHandler);

const port = Number(process.env.PORT || 3000);
let server;
await ensureAuthSchema();
server = app.listen(port, () => console.log(`API lista en puerto ${port}.`));

async function shutdown() {
  server.close(async () => {
    await pool.end();
    process.exit(0);
  });
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
