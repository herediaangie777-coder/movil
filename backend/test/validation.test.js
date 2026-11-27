import assert from 'node:assert/strict';
import test from 'node:test';
import {
  emailAddress,
  dateOnly,
  fixedScaleNumber,
  integerId,
  optionalText,
} from '../src/validation.js';

test('normalizes valid emails and rejects malformed addresses', () => {
  assert.equal(emailAddress(' USER@Example.COM ', 'correo', 40, true), 'user@example.com');
  assert.throws(() => emailAddress('not-an-email', 'correo', 40, true), { status: 400 });
});

test('treats blank optional text as null and enforces the maximum length', () => {
  assert.equal(optionalText('   ', 'telefono', 15), null);
  assert.throws(() => optionalText('123456', 'telefono', 5), { status: 400 });
});

test('validates integer identifiers and fixed decimal precision', () => {
  assert.equal(integerId('12', 'id'), 12);
  assert.throws(() => integerId('0', 'id'), { status: 400 });
  assert.equal(fixedScaleNumber('1.25', 'cantidad'), 1.25);
  assert.throws(() => fixedScaleNumber('1.255', 'cantidad'), { status: 400 });
});

test('accepts valid calendar dates and rejects impossible dates', () => {
  assert.equal(dateOnly('2026-11-27', 'fecha'), '2026-11-27');
  assert.throws(() => dateOnly('2026-02-30', 'fecha'), { status: 400 });
});
