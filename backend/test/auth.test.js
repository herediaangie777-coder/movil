import assert from 'node:assert/strict';
import test from 'node:test';
import { requireAuth } from '../src/middleware/auth.js';

function callRequireAuth({ nodeEnv, bypass, address, authorization }) {
  const previousNodeEnv = process.env.NODE_ENV;
  const previousBypass = process.env.AUTH_BYPASS_LOCAL;
  process.env.NODE_ENV = nodeEnv;
  process.env.AUTH_BYPASS_LOCAL = bypass;

  const req = {
    headers: authorization ? { authorization } : {},
    socket: { remoteAddress: address },
  };
  let nextError;
  requireAuth(req, {}, (error) => {
    nextError = error;
  });

  if (previousNodeEnv === undefined) delete process.env.NODE_ENV;
  else process.env.NODE_ENV = previousNodeEnv;
  if (previousBypass === undefined) delete process.env.AUTH_BYPASS_LOCAL;
  else process.env.AUTH_BYPASS_LOCAL = previousBypass;

  return { req, nextError };
}

test('allows an explicit development bypass from loopback and sets a local user', () => {
  const { req, nextError } = callRequireAuth({
    nodeEnv: 'development',
    bypass: 'true',
    address: '::ffff:127.0.0.1',
  });

  assert.equal(nextError, undefined);
  assert.deepEqual(req.user, {
    sub: '1',
    id_usuario: 1,
    rol: 'Administrador',
  });
});

test('does not allow the bypass outside development', () => {
  const { nextError } = callRequireAuth({
    nodeEnv: 'production',
    bypass: 'true',
    address: '127.0.0.1',
  });

  assert.equal(nextError?.status, 401);
});

test('requires a JWT in production when the bypass is explicitly false', () => {
  const { nextError } = callRequireAuth({
    nodeEnv: 'production',
    bypass: 'false',
    address: '127.0.0.1',
  });

  assert.equal(nextError?.status, 401);
});

test('does not allow the bypass from a non-loopback address', () => {
  const { nextError } = callRequireAuth({
    nodeEnv: 'development',
    bypass: 'true',
    address: '192.0.2.10',
  });

  assert.equal(nextError?.status, 401);
});
