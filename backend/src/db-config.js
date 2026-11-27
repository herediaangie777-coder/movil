export function resolvePgSsl(setting = process.env.PGSSL, nodeEnv = process.env.NODE_ENV) {
  const mode = (setting || 'auto').trim().toLowerCase();
  if (mode === 'false' || mode === 'disable' || mode === 'disabled') return false;
  if (mode === 'true' || mode === 'require') return { rejectUnauthorized: false };
  if (mode === 'verify-full') return { rejectUnauthorized: true };
  if (mode === 'auto') {
    return nodeEnv === 'production' ? { rejectUnauthorized: true } : false;
  }
  throw new Error('PGSSL debe ser auto, true, false, require, verify-full o disable.');
}
