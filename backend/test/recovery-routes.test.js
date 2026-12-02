import assert from 'node:assert/strict';
import { once } from 'node:events';
import express from 'express';
import test from 'node:test';

process.env.DATABASE_URL ??= 'postgres://test:test@127.0.0.1:5432/test';
process.env.NODE_ENV = 'test';
process.env.AUTH_BYPASS_LOCAL = 'false';

const [{ default: routes, publicRoutes }, { errorHandler }] = await Promise.all([
  import('../src/routes.js'),
  import('../src/errors.js'),
]);

test('password recovery endpoints are public and validate without a session', async (t) => {
  const app = express();
  app.use(express.json());
  app.use('/api', publicRoutes);
  app.use('/api', routes);
  app.use(errorHandler);

  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => error ? reject(error) : resolve());
  }));

  const apiBaseUrl = `http://127.0.0.1:${server.address().port}/api`;
  const baseUrl = `${apiBaseUrl}/auth/password`;
  for (const endpoint of ['forgot', 'verify', 'reset']) {
    const response = await fetch(`${baseUrl}/${endpoint}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({}),
    });

    assert.equal(response.status, 400, `${endpoint} should not require JWT`);
    const body = await response.json();
    assert.equal(body.error?.code, 'VALIDATION_ERROR');
  }

  const protectedResponse = await fetch(`${apiBaseUrl}/auth/me`, {
    headers: { accept: 'application/json' },
  });
  assert.equal(protectedResponse.status, 401);
});
