import { pool } from './db.js';

export async function ensureAuthSchema() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS public.auth_password_resets (
      id_usuario integer PRIMARY KEY
        REFERENCES public.usuarios(id_usuario) ON DELETE CASCADE,
      codigo_hash char(64),
      codigo_expira_en timestamptz,
      intentos smallint NOT NULL DEFAULT 0 CHECK (intentos BETWEEN 0 AND 5),
      reset_token_hash char(64),
      reset_token_expira_en timestamptz,
      solicitado_en timestamptz NOT NULL DEFAULT now()
    )
  `);
}
