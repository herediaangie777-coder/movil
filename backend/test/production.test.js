import assert from 'node:assert/strict';
import test from 'node:test';

process.env.DATABASE_URL ??= 'postgres://test:test@127.0.0.1:5432/test';
const { pool } = await import('../src/db.js');
const {
  addProductionDetail,
  createProduction,
  finalizeProduction,
  updateProduction,
} = await import('../src/controllers/production.js');

test('creates production with estimated frozen quantity derived from input and waste', async () => {
  const lot = originLot(5, 10);
  let order;
  let insertParams;
  const client = {
    async query(sql, params = []) {
      const statement = sql.replace(/\s+/g, ' ').trim();
      if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(statement)) return { rows: [] };
      if (statement.startsWith('SELECT l.id_lote')) return { rows: [lot] };
      if (statement.startsWith('INSERT INTO public.produccion')) {
        insertParams = params;
        order = {
          id_produccion: 9,
          id_usuario: params[0],
          id_lote_origen: params[1],
          fecha_produccion: params[2] ?? '2026-12-02',
          cantidad_a_procesar: params[3],
          merma: params[4],
          observaciones: params[5],
          cantidad_estimada_congelada: params[6],
          estado: 'En proceso',
        };
        return { rows: [{ id_produccion: order.id_produccion }] };
      }
      if (statement.startsWith('UPDATE public.lotes')) {
        lot.cantidad_disponible -= Number(params[1]);
        return { rows: [] };
      }
      if (statement.startsWith('SELECT pr.id_produccion, pr.id_usuario')) {
        return { rows: [{ ...order, productos_obtenidos: [] }] };
      }
      assert.fail(`Consulta no esperada en prueba: ${statement}`);
    },
    release() {},
  };
  const originalConnect = pool.connect;
  pool.connect = async () => client;
  let response;
  try {
    await createProduction(
      {
        body: {
          id_lote_origen: 5,
          cantidad_a_procesar: 5,
          merma: 1,
          fecha_produccion: '2026-12-02',
          observaciones: '',
        },
        user: { id_usuario: 2 },
      },
      {
        status() { return this; },
        json(body) { response = body; },
      },
    );
  } finally {
    pool.connect = originalConnect;
  }

  assert.equal(insertParams[6], 4);
  assert.equal(response.produccion.cantidad_estimada_congelada, 4);
  assert.equal(lot.cantidad_disponible, 5);
});

function installFakeClient(order, lots) {
  const client = {
    async query(sql, params = []) {
      const statement = sql.replace(/\s+/g, ' ').trim();
      if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(statement)) {
        return { rows: [] };
      }
      if (statement.startsWith('SELECT id_produccion, id_lote_origen')) {
        return { rows: [{ ...order }] };
      }
      if (statement.includes('AS kg_obtenidos')) {
        return { rows: [{ kg_obtenidos: 0 }] };
      }
      if (statement.includes('WHERE l.id_lote = ANY')) {
        const ids = params[0].map(Number);
        return { rows: lots.filter((lot) => ids.includes(lot.id_lote)) };
      }
      if (statement.includes('SET cantidad_disponible = cantidad_disponible + $2 - $3')) {
        const lot = lots.find((item) => item.id_lote === Number(params[0]));
        lot.cantidad_disponible += Number(params[1]) - Number(params[2]);
        return { rows: [] };
      }
      if (statement.includes('SET cantidad_disponible = cantidad_disponible + $2')) {
        const lot = lots.find((item) => item.id_lote === Number(params[0]));
        lot.cantidad_disponible += Number(params[1]);
        return { rows: [] };
      }
      if (statement.includes('SET cantidad_disponible = cantidad_disponible - $2')) {
        const lot = lots.find((item) => item.id_lote === Number(params[0]));
        lot.cantidad_disponible -= Number(params[1]);
        return { rows: [] };
      }
      if (statement.startsWith('UPDATE public.produccion')) {
        order.id_lote_origen = Number(params[1]);
        order.fecha_produccion = params[2];
        order.cantidad_a_procesar = Number(params[3]);
        order.merma = Number(params[4]);
        order.observaciones = params[5];
        return { rows: [] };
      }
      if (statement.startsWith('SELECT pr.id_produccion, pr.id_usuario')) {
        const origin = lots.find(
          (lot) => lot.id_lote === Number(order.id_lote_origen),
        );
        return {
          rows: [{
            ...order,
            fecha_finalizacion: null,
            numero_lote_origen: `LOT-${origin.id_lote}`,
            producto_origen: 'Fresa fresca',
            usuario_nombre: 'Ana',
            usuario_apellido: 'Pérez',
            productos_obtenidos: [],
          }],
        };
      }
      assert.fail(`Consulta no esperada en prueba: ${statement}`);
    },
    release() {},
  };
  return client;
}

function originLot(id, quantity) {
  return {
    id_lote: id,
    cantidad_disponible: quantity,
    fecha_vencimiento: '2027-01-01',
    es_transformable: true,
    estado: true,
    tipo_producto: 'Fresca',
    producto_activo: true,
    vigente: true,
  };
}

function installWorkflowClient(order) {
  const details = [];
  const lots = [];
  let nextDetailId = 1;
  const product = {
    id_producto: 20,
    tipo_producto: 'Congelada',
    unidad_medida: 'bolsa',
    peso_unidad_kg: 0.5,
    estado: true,
    presentacion: 'Bolsa de 500 g',
  };
  return {
    details,
    lots,
    async query(sql, params = []) {
      const statement = sql.replace(/\s+/g, ' ').trim();
      if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(statement)) {
        return { rows: [] };
      }
      if (statement.startsWith('SELECT id_produccion, cantidad_a_procesar, estado')) {
        return { rows: [{ ...order }] };
      }
      if (statement.startsWith('SELECT id_producto, tipo_producto, unidad_medida, peso_unidad_kg, estado')) {
        return { rows: [{ ...product }] };
      }
      if (statement.startsWith('SELECT id_ubicacion FROM public.ubicaciones')) {
        return { rows: [{ id_ubicacion: Number(params[0]) }] };
      }
      if (statement.startsWith('SELECT $1::date >= CURRENT_DATE AS valid')) {
        return { rows: [{ valid: true }] };
      }
      if (statement.includes('AS kg_obtenidos') && statement.includes('AS cantidad_detalles')) {
        const kg = details.reduce(
          (total, detail) => total + detail.cantidad_obtenida * product.peso_unidad_kg,
          0,
        );
        return {
          rows: [{
            kg_obtenidos: kg,
            cantidad_detalles: details.length,
          }],
        };
      }
      if (statement.startsWith('SELECT COUNT(*)::integer AS cantidad')) {
        return { rows: [{ cantidad: details.length }] };
      }
      if (statement.startsWith('INSERT INTO public.detalle_produccion')) {
        const detail = {
          id_detalle_produccion: nextDetailId++,
          id_produccion: Number(params[0]),
          id_producto: Number(params[1]),
          cantidad_obtenida: Number(params[2]),
          unidad_medida: 'bolsa',
        };
        details.push(detail);
        return { rows: [{ id_detalle_produccion: detail.id_detalle_produccion }] };
      }
      if (statement.startsWith('INSERT INTO public.lotes')) {
        lots.push({
          numero_lote: params[0],
          id_detalle_produccion: Number(params[1]),
          fecha_vencimiento: params[2],
          cantidad_disponible: Number(params[3]),
          id_ubicacion: Number(params[4]),
          estado: false,
        });
        return { rows: [] };
      }
      if (statement.startsWith('SELECT pr.id_produccion, pr.id_usuario')) {
        return {
          rows: [{
            ...order,
            id_usuario: 1,
            id_lote_origen: 1,
            fecha_produccion: '2026-12-01',
            fecha_finalizacion: order.fecha_finalizacion ?? null,
            merma: order.merma ?? 0,
            observaciones: null,
            numero_lote_origen: 'LOT-001',
            producto_origen: 'Fresa fresca',
            usuario_nombre: 'Ana',
            usuario_apellido: 'Pérez',
            productos_obtenidos: details.map((detail) => {
              const lot = lots.find(
                (item) =>
                  item.id_detalle_produccion === detail.id_detalle_produccion,
              );
              return {
                ...detail,
                producto: product.presentacion,
                peso_unidad_kg: product.peso_unidad_kg,
                id_lote: lot ? detail.id_detalle_produccion + 100 : null,
                numero_lote: lot?.numero_lote ?? null,
                fecha_vencimiento: lot?.fecha_vencimiento ?? null,
                id_ubicacion: lot?.id_ubicacion ?? null,
              };
            }),
          }],
        };
      }
      if (statement.startsWith('SELECT COALESCE(SUM(dp.cantidad_obtenida * p.peso_unidad_kg)')) {
        const kg = details.reduce(
          (total, detail) => total + detail.cantidad_obtenida * product.peso_unidad_kg,
          0,
        );
        return { rows: [{ kg_obtenidos: kg }] };
      }
      if (statement.startsWith('SELECT $1::numeric < $2::numeric AS excede')) {
        const input = Number(params[0]);
        const output = Number(params[1]);
        return {
          rows: [{ excede: input < output, merma: Math.max(0, input - output) }],
        };
      }
      if (statement.startsWith('UPDATE public.lotes l SET estado = true')) {
        lots.forEach((lot) => {
          lot.estado = true;
        });
        return { rows: [] };
      }
      if (statement.startsWith('UPDATE public.produccion SET merma =')) {
        order.merma = Number(params[1]);
        order.estado = 'Finalizada';
        order.fecha_finalizacion = '2026-12-02T10:00:00';
        return { rows: [] };
      }
      assert.fail(`Consulta no esperada en prueba: ${statement}`);
    },
    release() {},
  };
}

async function updateOrder({ originId, quantity, lots }) {
  const order = {
    id_produccion: 4,
    id_lote_origen: 1,
    cantidad_a_procesar: 5,
    estado: 'En proceso',
    fecha_produccion: '2026-12-01',
    merma: 0,
    observaciones: null,
  };
  const client = installFakeClient(order, lots);
  const originalConnect = pool.connect;
  pool.connect = async () => client;
  let response;
  try {
    await updateProduction(
      {
        params: { id: '4' },
        body: {
          id_lote_origen: originId,
          cantidad_a_procesar: quantity,
          merma: 0.25,
          fecha_produccion: '2026-12-02',
          observaciones: 'Orden corregida',
        },
        user: { id_usuario: 1 },
      },
      { json: (body) => (response = body) },
    );
  } finally {
    pool.connect = originalConnect;
  }
  return { order, lots, response };
}

test('edits an in-progress order and adjusts its original lot transactionally', async () => {
  const { order, lots, response } = await updateOrder({
    originId: 1,
    quantity: 8,
    lots: [originLot(1, 10)],
  });

  assert.equal(lots[0].cantidad_disponible, 7);
  assert.equal(order.cantidad_a_procesar, 8);
  assert.equal(order.merma, 0.25);
  assert.equal(order.observaciones, 'Orden corregida');
  assert.equal(response.produccion.id_produccion, 4);
});

test('moving an order restores the previous lot and reserves the selected lot', async () => {
  const { lots } = await updateOrder({
    originId: 2,
    quantity: 8,
    lots: [originLot(1, 10), originLot(2, 20)],
  });

  assert.equal(lots[0].cantidad_disponible, 15);
  assert.equal(lots[1].cantidad_disponible, 12);
});

test('stores multiple output details inactive until finalization', async () => {
  const order = {
    id_produccion: 4,
    cantidad_a_procesar: 1,
    estado: 'En proceso',
    merma: 0,
  };
  const client = installWorkflowClient(order);
  const originalConnect = pool.connect;
  pool.connect = async () => client;
  const addResponse = () => ({
    status() {
      return this;
    },
    json(body) {
      return body;
    },
  });
  try {
    for (let count = 0; count < 2; count += 1) {
      await addProductionDetail(
        {
          params: { id: '4' },
          body: {
            id_producto: 20,
            cantidad_obtenida: 1,
            id_ubicacion: 3,
            fecha_vencimiento: '2027-01-01',
          },
        },
        addResponse(),
      );
    }

    assert.equal(client.details.length, 2);
    assert.equal(client.lots.every((lot) => lot.estado === false), true);
    assert.equal(order.estado, 'En proceso');
    await assert.rejects(
      () =>
        addProductionDetail(
          {
            params: { id: '4' },
            body: {
              id_producto: 20,
              cantidad_obtenida: 1,
              id_ubicacion: 3,
              fecha_vencimiento: '2027-01-01',
            },
          },
          addResponse(),
        ),
      /supera los kg procesados/,
    );

    let response;
    await finalizeProduction(
      { params: { id: '4' }, body: {} },
      { json: (body) => (response = body) },
    );
    assert.equal(order.estado, 'Finalizada');
    assert.equal(client.lots.every((lot) => lot.estado === true), true);
    assert.equal(response.produccion.productos_obtenidos.length, 2);
  } finally {
    pool.connect = originalConnect;
  }
});
