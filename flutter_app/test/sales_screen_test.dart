import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/screens/sales_screen.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('muestra historial y detalle de venta', (tester) async {
    final controller = _controller();
    controller.login('admin@fresas.co', 'Admin123');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SalesScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Ventas'), findsOneWidget);
    expect(find.text('# V-1058'), findsOneWidget);
    expect(find.text('Registrar venta'), findsOneWidget);
    expect(find.byTooltip('Ver detalle'), findsAtLeastNWidgets(1));

    await tester.tap(find.byTooltip('Ver detalle').first);
    await tester.pumpAndSettle();
    expect(find.text('Detalle V-1058'), findsOneWidget);
    expect(find.text('Cliente General / Final'), findsWidgets);
    expect(find.textContaining('no se editan'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('prepara cabecera automática y continúa a los detalles',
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
        home: Scaffold(body: SalesScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Venta nueva · número automático'));
    await tester.pumpAndSettle();
    for (final field in [
      '# Venta',
      'Tipo venta',
      'Fecha venta',
      'IVA',
      'Descuento',
      'Total a pagar',
    ]) {
      expect(find.text(field), findsWidgets);
    }

    await tester.tap(find.text('Continuar a detalles'));
    await tester.pumpAndSettle();
    expect(find.text('Venta nueva · número automático'), findsOneWidget);
    final productGrid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (productGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      2,
    );
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => (image.image as AssetImage).assetName),
      contains('assets/images/strawberry_fresh.png'),
    );
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => (image.image as AssetImage).assetName),
      contains('assets/images/strawberry_tray.png'),
    );
    final frozenOption = find.text('Fresa Congelada');
    await tester.ensureVisible(frozenOption);
    await tester.tap(find.text('Fresa Congelada'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => (image.image as AssetImage).assetName),
      contains('assets/images/strawberry_frozen.png'),
    );
    await tester.tap(find.text('Fresa Fresca'));
    await tester.pumpAndSettle();
    expect(find.text('Lote'), findsNothing);

    final productCard = find.text('Fresa Extra').first;
    await tester.ensureVisible(productCard);
    await tester.pumpAndSettle();
    await tester.tap(productCard);
    await tester.pumpAndSettle();
    expect(find.text('Lote'), findsOneWidget);
    expect(find.text('Unidad medida'), findsOneWidget);
    expect(find.text('Precio unitario'), findsOneWidget);
    expect(find.text('Subtotal'), findsOneWidget);

    final lotSelector = find.byType(DropdownButtonFormField<int?>);
    await tester.ensureVisible(lotSelector);
    await tester.pumpAndSettle();
    await tester.tap(lotSelector);
    await tester.pumpAndSettle();
    expect(find.textContaining('LOT-2401'), findsOneWidget);
    await tester.tap(find.textContaining('LOT-2401'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Aumentar cantidad'));
    await tester.pumpAndSettle();
    final registerDetail = find.text('Agregar a la orden');
    await tester.ensureVisible(registerDetail);
    await tester.pumpAndSettle();
    await tester.tap(registerDetail);
    await tester.pumpAndSettle();
    expect(find.text('Ver orden y cobrar'), findsOneWidget);
    await tester.tap(find.text('Ver orden y cobrar'));
    await tester.pumpAndSettle();
    expect(
        find.text('# Venta · número asignado al finalizar.'), findsOneWidget);
    expect(find.textContaining('Lote: LOT-2401'), findsOneWidget);
    expect(find.textContaining('1.50 kg ×'), findsOneWidget);
    expect(find.text('Agregar detalle'), findsOneWidget);
    expect(find.text('Finalizar venta'), findsOneWidget);
    await tester.tap(find.byTooltip('Aumentar cantidad').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('2.00 kg ×'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}

PosController _controller() => PosController(
      apiClient: ApiClient(
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
