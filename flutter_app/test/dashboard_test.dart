import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/screens/dashboard_screen.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('muestra cuatro KPIs sin overflow en móvil claro y oscuro',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final controller = PosController(
        apiClient: ApiClient(
          client: MockClient((_) async => http.Response('{}', 500)),
        ),
      );
      controller.login('admin@fresas.co', 'Admin123');
      controller.expiryAlerts = [
        {
          'presentacion': 'Fresa en bandeja de calibre grande',
          'numero_lote': 'LOT-2401',
          'cantidad_disponible': 3,
          'unidad_medida': 'bandejas',
          'fecha_vencimiento': '2026-12-02',
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: DashboardScreen(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ventas del Día'), findsOneWidget);
      expect(find.text('Ingresos del Mes'), findsOneWidget);
      expect(find.text('Stock Fresco Crítico'), findsOneWidget);
      expect(find.text('Rend. Transformación'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<DashboardPeriod>),
          findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(find.text('Distribución de stock'), findsOneWidget);
      expect(find.text('Derivados / Lotes'), findsNothing);
      expect(find.text('Vence 02/12/2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
