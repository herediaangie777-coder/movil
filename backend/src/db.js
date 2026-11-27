import pg from 'pg';
import { resolvePgSsl } from './db-config.js';

const { Pool } = pg;

if (!process.env.DATABASE_URL) {
  throw new Error('DATABASE_URL debe contener la cadena de conexión PostgreSQL.');
}

export const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: resolvePgSsl(),
});

pool.on('error', (error) => {
  console.error('Error inesperado en el pool PostgreSQL:', error);
});
