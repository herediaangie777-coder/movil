import assert from 'node:assert/strict';
import test from 'node:test';
import { resolvePgSsl } from '../src/db-config.js';

test('disables PostgreSQL SSL automatically for local development', () => {
  assert.equal(resolvePgSsl('auto', 'development'), false);
});

test('enables PostgreSQL SSL automatically in production', () => {
  assert.deepEqual(resolvePgSsl('auto', 'production'), { rejectUnauthorized: true });
});

test('allows explicit SSL configuration for provider requirements', () => {
  assert.equal(resolvePgSsl('disable', 'production'), false);
  assert.deepEqual(resolvePgSsl('require', 'development'), { rejectUnauthorized: false });
  assert.deepEqual(resolvePgSsl('verify-full', 'production'), { rejectUnauthorized: true });
  assert.throws(() => resolvePgSsl('invalid', 'development'));
});
