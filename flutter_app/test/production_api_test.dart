import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('crea y edita una orden; agrega detalle mediante la API', () async {
    final requests = <http.Request>[];
    final expiry = DateTime.now().add(const Duration(days: 180));
    final production = <String, dynamic>{};

    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' && request.url.path == '/api/produccion') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          production
            ..['id_produccion'] = 101
            ..['id_usuario'] = 1
            ..['id_lote_origen'] = body['id_lote_origen']
            ..['cantidad_a_procesar'] = body['cantidad_a_procesar']
            ..['merma'] = body['merma']
            ..['fecha_produccion'] = '${body['fecha_produccion']}T09:00:00'
            ..['estado'] = 'En proceso'
            ..['fecha_finalizacion'] = null
            ..['observaciones'] = body['observaciones']
            ..['numero_lote_origen'] = 'LOT-001'
            ..['usuario_nombre'] = 'Ana'
            ..['usuario_apellido'] = 'Pérez'
            ..['productos_obtenidos'] = <dynamic>[];
          return http.Response(
            jsonEncode({'produccion': production}),
            201,
          );
        }
        if (request.method == 'PUT' &&
            request.url.path == '/api/produccion/101') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          production
            ..['id_lote_origen'] = body['id_lote_origen']
            ..['cantidad_a_procesar'] = body['cantidad_a_procesar']
            ..['merma'] = body['merma']
            ..['fecha_produccion'] = '${body['fecha_produccion']}T09:00:00'
            ..['observaciones'] = body['observaciones'];
          return http.Response(
            jsonEncode({'produccion': production}),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/produccion/101/detalles') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final outputs = production['productos_obtenidos'] as List<dynamic>;
          outputs.add({
            'id_detalle_produccion': 800 + outputs.length,
            'id_producto': body['id_producto'],
            'producto': 'Bolsa de 500 g',
            'peso_unidad_kg': 0.5,
            'cantidad_obtenida': body['cantidad_obtenida'],
            'unidad_medida': 'bolsa',
            'id_lote': 501 + outputs.length,
            'numero_lote': 'P101-${outputs.length + 1}',
            'fecha_vencimiento': body['fecha_vencimiento'],
            'id_ubicacion': body['id_ubicacion'],
          });
          return http.Response(
            jsonEncode({'produccion': production}),
            201,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/produccion/101/finalizar') {
          production
            ..['estado'] = 'Finalizada'
            ..['fecha_finalizacion'] = '2026-12-02T10:00:00'
            ..['merma'] = 0.5;
          return http.Response(
            jsonEncode({'produccion': production}),
            200,
          );
        }

        final payload = switch (request.url.path) {
          '/api/dashboard' => {
              'stock': <dynamic>[],
              'alertas_vencimiento': <dynamic>[],
              'fecha': '2026-12-02T10:00:00',
            },
          '/api/productos' => {
              'productos': [
                {
                  'id_producto': 10,
                  'presentacion': 'Fresa Extra',
                  'nombre_categoria': 'Fresca',
                  'tipo_producto': 'Fresca',
                  'precio_venta_detal': 12000,
                  'precio_venta_mayorista': 10000,
                  'stock_vendible': 10,
                  'peso_unidad_kg': null,
                },
                {
                  'id_producto': 20,
                  'presentacion': 'Bolsa de 500 g',
                  'nombre_categoria': 'Congelados',
                  'tipo_producto': 'Congelada',
                  'precio_venta_detal': 9000,
                  'precio_venta_mayorista': 8000,
                  'stock_vendible': 0,
                  'peso_unidad_kg': 0.5,
                },
              ],
            },
          '/api/lotes' => {
              'lotes': [
                {
                  'id_lote': 10,
                  'id_producto': 10,
                  'numero_lote': 'LOT-001',
                  'id_detalle_compra': 1,
                  'id_detalle_produccion': null,
                  'fecha_ingreso': '2026-12-01',
                  'fecha_vencimiento':
                      '${expiry.year.toString().padLeft(4, '0')}-'
                          '${expiry.month.toString().padLeft(2, '0')}-'
                          '${expiry.day.toString().padLeft(2, '0')}',
                  'tipo_empaque': 'Caja',
                  'cantidad_disponible': 10,
                  'id_ubicacion': 3,
                  'es_transformable': true,
                  'estado': true,
                  'tipo_producto': 'Fresca',
                  'unidad_medida': 'kg',
                  'presentacion': 'Fresa Extra',
                  'nombre_ubicacion': 'Bodega',
                },
              ],
            },
          '/api/clientes' => {'clientes': <dynamic>[]},
          '/api/ventas' => {'ventas': <dynamic>[]},
          '/api/produccion' => {
              'producciones': production.isEmpty ? <dynamic>[] : [production]
            },
          _ => <String, dynamic>{},
        };
        return http.Response(jsonEncode(payload), 200);
      }),
    )..accessToken = 'jwt-production';
    final controller = PosController(apiClient: client);

    await controller.refreshOperationalData();
    final sourceLot = controller.availableLots().first;
    final created = await controller.registerProductionOnline(
      lot: sourceLot,
      inputKg: 2,
      wasteKg: 0.1,
      productionDate: DateTime(2026, 12, 1),
      observations: 'Turno inicial',
    );
    expect(created.id, 101);
    final createRequest = requests.firstWhere(
      (request) =>
          request.method == 'POST' && request.url.path == '/api/produccion',
    );
    final createBody = jsonDecode(createRequest.body) as Map<String, dynamic>;
    expect(createBody['id_lote_origen'], sourceLot.id);
    expect(
      createBody.keys.toSet(),
      {
        'id_lote_origen',
        'cantidad_a_procesar',
        'merma',
        'fecha_produccion',
        'observaciones',
      },
    );
    expect(createBody['fecha_produccion'], '2026-12-01');
    expect(createBody['merma'], 0.1);
    expect(createBody['observaciones'], 'Turno inicial');

    final currentOrder = controller.productionOrders.first;
    final currentLot = controller.availableLots().first;
    await controller.updateProduction(
      order: currentOrder,
      lot: currentLot,
      inputKg: 1.5,
      wasteKg: 0.1,
      productionDate: DateTime(2026, 12, 2),
      observations: 'Turno actualizado',
    );
    final updateRequest = requests.firstWhere(
      (request) =>
          request.method == 'PUT' && request.url.path == '/api/produccion/101',
    );
    expect(
      (jsonDecode(updateRequest.body)
          as Map<String, dynamic>)['id_lote_origen'],
      10,
    );

    await controller.addProductionDetailOnline(
      order: controller.productionOrders.first,
      outputProduct: controller.frozenProducts.first,
      packageCount: 1,
      expiry: expiry,
    );
    final detailRequest = requests.firstWhere(
      (request) =>
          request.method == 'POST' &&
          request.url.path == '/api/produccion/101/detalles',
    );
    expect(
      (jsonDecode(detailRequest.body) as Map<String, dynamic>)['id_ubicacion'],
      3,
    );
    expect(controller.productionOrders.first.status, 'En proceso');
    expect(controller.productionOrders.first.outputKg, 0.5);
    expect(controller.frozenProducts.first.stock, 0);

    await controller.addProductionDetailOnline(
      order: controller.productionOrders.first,
      outputProduct: controller.frozenProducts.first,
      packageCount: 1,
      expiry: expiry,
    );
    expect(controller.productionOrders.first.outputs, hasLength(2));
    expect(controller.productionOrders.first.outputKg, 1);

    await controller.completeProductionOnline(
      order: controller.productionOrders.first,
    );
    expect(controller.productionOrders.first.status, 'Finalizada');
    expect(controller.productionOrders.first.outputKg, 1);
    expect(controller.productionOrders.first.finalizedAt, isNotNull);
    expect(controller.frozenProducts.first.stock, 2);
    expect(
      requests.any(
        (request) =>
            request.method == 'POST' &&
            request.url.path == '/api/produccion/101/detalles',
      ),
      isTrue,
    );
    expect(
      requests.any(
        (request) =>
            request.url.path == '/api/compras' ||
            request.url.path == '/api/ubicaciones',
      ),
      isFalse,
    );
    expect(
      requests.any(
        (request) =>
            request.method == 'POST' &&
            request.url.path == '/api/produccion/101/finalizar',
      ),
      isTrue,
    );

    controller.dispose();
  });
}
