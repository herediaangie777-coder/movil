const localWebOrigins = [
  'http://localhost:56362',
  'http://127.0.0.1:56362',
];

export function corsOptions(configuredOrigin = process.env.CORS_ORIGIN || '*') {
  if (configuredOrigin.trim() === '*') {
    return { origin: '*' };
  }

  const allowedOrigins = new Set([
    ...configuredOrigin
      .split(',')
      .map((origin) => origin.trim())
      .filter(Boolean),
    ...localWebOrigins,
  ]);
  return { origin: [...allowedOrigins] };
}
