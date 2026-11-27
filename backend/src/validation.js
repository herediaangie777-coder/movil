import { AppError } from './errors.js';

export function requiredText(value, field, max = 200) {
  if (typeof value !== 'string' || value.trim().length === 0 || value.trim().length > max) {
    throw new AppError(400, `${field} es obligatorio (máximo ${max} caracteres).`, 'VALIDATION_ERROR');
  }
  return value.trim();
}

export function positiveNumber(value, field, allowZero = false) {
  if (
    value === null ||
    value === undefined ||
    (typeof value === 'string' && value.trim() === '')
  ) {
    throw new AppError(400, `${field} debe ser un número válido.`, 'VALIDATION_ERROR');
  }
  const number = Number(value);
  if (!Number.isFinite(number) || (allowZero ? number < 0 : number <= 0)) {
    throw new AppError(400, `${field} debe ser un número ${allowZero ? 'mayor o igual a 0' : 'mayor a 0'}.`, 'VALIDATION_ERROR');
  }
  return number;
}

export function integerId(value, field = 'id') {
  const id = Number(value);
  if (!Number.isSafeInteger(id) || id <= 0) {
    throw new AppError(400, `${field} no es válido.`, 'VALIDATION_ERROR');
  }
  return id;
}

export function optionalIntegerId(value, field = 'id') {
  if (value === undefined || value === null || value === '') return null;
  return integerId(value, field);
}

export function optionalText(value, field, max = 200) {
  if (value === undefined || value === null || value === '') return null;
  if (typeof value !== 'string') {
    throw new AppError(400, `${field} debe ser texto.`, 'VALIDATION_ERROR');
  }
  const text = value.trim();
  if (text.length === 0) return null;
  if (text.length > max) {
    throw new AppError(400, `${field} supera el máximo de ${max} caracteres.`, 'VALIDATION_ERROR');
  }
  return text;
}

export function emailAddress(value, field, max, required = false) {
  const email = optionalText(value, field, max)?.toLowerCase() ?? null;
  if (required && !email) {
    throw new AppError(400, `${field} es obligatorio.`, 'VALIDATION_ERROR');
  }
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    throw new AppError(400, `${field} no tiene un formato válido.`, 'VALIDATION_ERROR');
  }
  return email;
}

export function fixedScaleNumber(value, field, scale = 2, allowZero = false) {
  const number = positiveNumber(value, field, allowZero);
  const factor = 10 ** scale;
  if (Math.abs(number * factor - Math.round(number * factor)) > 1e-8) {
    throw new AppError(400, `${field} admite máximo ${scale} decimales.`, 'VALIDATION_ERROR');
  }
  return number;
}

export function dateOnly(value, field) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw new AppError(400, `${field} debe tener formato YYYY-MM-DD.`, 'VALIDATION_ERROR');
  }
  const date = new Date(`${value}T00:00:00.000Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
    throw new AppError(400, `${field} no es una fecha válida.`, 'VALIDATION_ERROR');
  }
  return value;
}

export function productRules(body) {
  const tipo = requiredText(body.tipo_producto, 'tipo_producto', 10);
  const unidad = requiredText(body.unidad_medida, 'unidad_medida', 15);
  const peso = body.peso_unidad_kg;

  if (tipo === 'Fresca') {
    if (unidad !== 'kg' || (peso !== undefined && peso !== null && peso !== '')) {
      throw new AppError(400, 'Fresca debe usar kg y no admite peso_unidad_kg.', 'PRODUCT_RULE_VIOLATION');
    }
    return { tipo, unidad, peso: null };
  }

  if (tipo === 'Congelada') {
    const weight = positiveNumber(peso, 'peso_unidad_kg');
    if (unidad !== 'bolsa') {
      throw new AppError(400, 'Congelada debe usar bolsa.', 'PRODUCT_RULE_VIOLATION');
    }
    return { tipo, unidad, peso: weight };
  }

  throw new AppError(400, 'tipo_producto debe ser Fresca o Congelada.', 'VALIDATION_ERROR');
}
