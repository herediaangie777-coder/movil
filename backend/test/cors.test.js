import assert from 'node:assert/strict';
import { once } from 'node:events';
import express from 'express';
import cors from 'cors';
import test from 'node:test';
import { corsOptions } from '../src/cors-config.js';

test('allows the configured frontend and the local Flutter web origins', async (t) => {
  const app = express();
  app.use(cors(corsOptions('https://fresas.example.com')));
  app.post('/api/auth/login', (_req, res) => res.sendStatus(200));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => error ? reject(error) : resolve());
  }));

  const url = `http://127.0.0.1:${server.address().port}/api/auth/login`;
  for (const origin of [
    'https://fresas.example.com',
    'http://localhost:56362',
    'http://127.0.0.1:56362',
  ]) {
    const response = await fetch(url, {
      method: 'OPTIONS',
      headers: {
        Origin: origin,
        'Access-Control-Request-Method': 'POST',
        'Access-Control-Request-Headers': 'content-type',
      },
    });
    assert.equal(response.headers.get('access-control-allow-origin'), origin);
  }

  const disallowed = await fetch(url, {
    method: 'OPTIONS',
    headers: {
      Origin: 'https://untrusted.example',
      'Access-Control-Request-Method': 'POST',
      'Access-Control-Request-Headers': 'content-type',
    },
  });
  assert.equal(disallowed.headers.get('access-control-allow-origin'), null);
});
