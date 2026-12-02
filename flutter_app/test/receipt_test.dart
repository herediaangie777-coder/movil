import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/screens/order_checkout_screen.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('el comprobante no muestra controles de impresora',
      (tester) async {
    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
    controller.login('admin@fresas.co', 'Admin123');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ReceiptScreen(sale: controller.sales.first),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Comprobante de venta'), findsOneWidget);
    expect(find.text('Vincular impresora Bluetooth'), findsNothing);
    expect(find.text('Ancho de papel térmico'), findsNothing);
    expect(find.textContaining('Bluetooth'), findsNothing);
    expect(find.text('Copiar / compartir comprobante'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
