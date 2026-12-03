import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/screens/production_screen.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('muestra el detalle de regla de negocio del backend',
      (tester) async {
    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/produccion') {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'BUSINESS_RULE_VIOLATION',
                  'message': 'Los datos no cumplen las reglas del negocio.',
                  'detail': 'El lote seleccionado no tiene saldo suficiente.',
                },
              }),
              400,
            );
          }
          return http.Response('{}', 200);
        }),
      ),
    );
    controller.login('admin@fresas.co', 'Admin123');
    controller
      ..isOfflineMode = false
      ..api.accessToken = 'jwt-production';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ProductionScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva producción'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Los datos no cumplen las reglas del negocio.\n'
        'El lote seleccionado no tiene saldo suficiente.',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('muestra código, lote y kilos cuando faltan detalles del error',
      (tester) async {
    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/produccion') {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'INSUFFICIENT_STOCK',
                  'message': 'Stock insuficiente en el lote de origen.',
                },
              }),
              409,
            );
          }
          return http.Response('{}', 200);
        }),
      ),
    );
    controller.login('admin@fresas.co', 'Admin123');
    final lot = controller.availableLots().first;
    controller
      ..isOfflineMode = false
      ..api.accessToken = 'jwt-production';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ProductionScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva producción'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Stock insuficiente en el lote de origen.\n'
        'Código: INSUFFICIENT_STOCK; lote: ${lot.code} (ID ${lot.id}); '
        'cantidad enviada: 1.00 kg.',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('muestra carga, error y vacío en la lista de producción',
      (tester) async {
    final controller = _controller();
    controller.login('admin@fresas.co', 'Admin123');
    controller.productionOrders.clear();
    controller.productionLoading = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ProductionScreen(controller: controller)),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    controller.productionLoading = false;
    controller.productionError = 'Servidor temporalmente no disponible.';
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('No se pudieron cargar las órdenes'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    controller.productionError = null;
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Sin órdenes de producción'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('registra una orden desde móvil con categoría y campos de orden',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _controller();
    controller.login('admin@fresas.co', 'Admin123');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ProductionScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Producción'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip('Ver detalle'), findsAtLeastNWidgets(1));

    await tester.tap(find.text('Nueva producción'));
    await tester.pumpAndSettle();

    for (final label in [
      'Categoría',
      'Lote disponible',
      'Fecha producción',
      'Kilos a producir',
      'Merma estimada',
      'Fecha finalización',
      'Observaciones',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'falta el campo $label');
    }

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kilos a producir'),
      '1.234',
    );
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.text('Máximo 2 decimales.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kilos a producir'),
      '1.50',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Merma estimada'),
      '0.001',
    );
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.text('Máximo 2 decimales.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kilos a producir'),
      '99999',
    );
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.text('Supera el saldo disponible.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kilos a producir'),
      '1.50',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Observaciones'),
      'Turno de la mañana',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Merma estimada'),
      '0.00',
    );
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    expect(
      controller.productionOrders
          .any((order) => order.observations == 'Turno de la mañana'),
      isTrue,
    );
    expect(find.byTooltip('Editar producción'), findsOneWidget);
    expect(find.byTooltip('Eliminar producción'), findsOneWidget);
    expect(find.byTooltip('Agregar detalle'), findsOneWidget);
    final statusDropdown = find.byKey(const ValueKey('production-status'));
    expect(statusDropdown, findsOneWidget);

    await tester.tap(statusDropdown);
    await tester.pumpAndSettle();
    expect(find.text('Finalizar'), findsOneWidget);
    await tester.tap(find.text('En proceso').last);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('registra un detalle y permite finalizar después',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _controller();
    controller.login('admin@fresas.co', 'Admin123');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ProductionScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    final addDetail = find.byTooltip('Agregar detalle').first;
    await tester.ensureVisible(addDetail);
    await tester.pumpAndSettle();
    await tester.tap(addDetail);
    await tester.pumpAndSettle();
    expect(find.textContaining('Registrar detalle ·'), findsOneWidget);
    expect(find.text('Producto de salida'), findsOneWidget);
    expect(find.text('Unidad medida'), findsOneWidget);
    expect(find.text('Ubicación de salida'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Cantidad obtenida'),
      '2',
    );
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(controller.productionOrders.first.outputs, hasLength(1));
    expect(controller.productionOrders.first.status, 'En proceso');

    await tester.tap(find.byTooltip('Ver detalle').first);
    await tester.pumpAndSettle();
    expect(find.text('Detalles obtenidos (1)'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Finalizar'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Finalizar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Finalizar OP-'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Finalizar producción'));
    await tester.pumpAndSettle();
    expect(controller.productionOrders.first.status, 'Finalizada');

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}

PosController _controller() => PosController(
      apiClient: ApiClient(
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
