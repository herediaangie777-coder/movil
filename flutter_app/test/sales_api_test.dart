import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/models/app_models.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('registra la venta con IVA y descuento y conserva el ID del servidor',
      () async {
    http.Request? createRequest;
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/ventas') {
          createRequest = request;
          return http.Response(
            jsonEncode({
              'venta': {
                'id_venta': 51,
                'fecha_venta': '2026-12-02T10:00:00',
                'iva': 2850,
                'total_pagar': 17850,
              },
            }),
            201,
          );
        }
        throw http.ClientException('Simulated read timeout');
      }),
    )..accessToken = 'jwt-sales';
    final controller = PosController(apiClient: client)
      ..isOfflineMode = false
      ..setCustomerType('Mayorista');
    final product = Product(
      id: '10',
      name: 'Fresa Extra',
      type: StrawberryType.fresh,
      presentation: 'Caja',
      priceDetal: 10000,
      priceWholesale: 8000,
      stock: 5,
    );
    final lot = SaleLot(
      id: 8,
      code: 'LOT-0008',
      productId: '10',
      expiresAt: DateTime.now().add(const Duration(days: 2)),
      remainingQuantity: 3,
    );
    controller.saleLots.add(lot);
    controller.addToCart(product, 2, lot: lot);

    final sale = await controller.submitSale(
      customerDocument: '900123456',
      customerName: 'Cliente mayorista',
      customerType: 'Mayorista',
      discount: 1000,
      taxRate: 0.19,
      paymentMethod: 'Efectivo',
      paymentReference: '',
    );

    expect(sale.id, 51);
    expect(sale.number, 'V-0051');
    expect(sale.total, 17850);
    expect(sale.createdAt, DateTime(2026, 12, 2, 10));
    expect(controller.sales.any((record) => record.id == sale.id), isTrue);
    expect(sale.lines.single.lotCode, 'LOT-0008');
    final body = jsonDecode(createRequest!.body) as Map<String, dynamic>;
    expect(body['numero_documento'], '900123456');
    expect(body['tipo_venta'], 'Mayorista');
    expect(body['iva'], 2850);
    expect(body['descuento_total'], 1000);
    expect(body['items'], [
      {'id_producto': 10, 'cantidad': 2, 'id_lote': 8},
    ]);

    controller.dispose();
  });

  test('carga detalles y anula una venta enviando motivo al backend', () async {
    final requests = <http.Request>[];
    var status = 'Registrada';
    var reason = '';

    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' &&
            request.url.path == '/api/ventas/51/anular') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          status = 'Anulada';
          reason = body['motivo_anulacion'] as String;
          return http.Response(
            jsonEncode({
              'venta': {
                'id_venta': 51,
                'estado': false,
                'motivo_anulacion': reason,
              },
            }),
            200,
          );
        }
        if (request.method == 'GET' && request.url.path == '/api/ventas') {
          return http.Response(
            jsonEncode({
              'ventas': [
                {
                  'id_venta': 51,
                  'numero_documento': '900123456',
                  'tipo_venta': 'Mayorista',
                  'fecha_venta': '2026-12-02T10:00:00',
                  'iva': 1900,
                  'descuento_total': 1000,
                  'total_pagar': 10900,
                  'estado': status,
                  'motivo_anulacion': reason,
                  'items': [
                    {
                      'id_detalle_venta': 71,
                      'id_producto': 10,
                      'producto': 'Fresa Extra',
                      'unidad_medida': 'kg',
                      'cantidad': 1,
                      'precio_unitario': 10000,
                      'id_lote': 8,
                      'numero_lote': 'LOT-0008',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    )..accessToken = 'jwt-sales';
    final controller = PosController(apiClient: client);

    await controller.refreshSales();
    expect(controller.sales, hasLength(1));
    expect(controller.sales.first.id, 51);
    expect(controller.sales.first.lines.single.name, 'Fresa Extra');
    expect(controller.sales.first.lines.single.lotCode, 'LOT-0008');
    expect(controller.sales.first.status, 'Registrada');

    await controller.cancelSale(
      sale: controller.sales.first,
      reason: 'Solicitud del cliente',
    );
    expect(controller.sales.first.status, 'Anulada');
    expect(controller.sales.first.cancellationReason, 'Solicitud del cliente');
    final request = requests.firstWhere(
      (item) => item.url.path == '/api/ventas/51/anular',
    );
    expect(
      (jsonDecode(request.body) as Map<String, dynamic>)['motivo_anulacion'],
      'Solicitud del cliente',
    );

    controller.dispose();
  });
}
