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
      expect(find.textContaining('Hola,'), findsNothing);
      expect(
        find.textContaining('Plaza Minorista José María Villa'),
        findsNothing,
      );
      expect(find.byTooltip('Actualizar datos'), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);

      final kpiCards =
          tester.widgetList<Card>(find.byType(Card)).take(4).toList();
      expect(
        kpiCards.map(
          (card) => (card.shape! as RoundedRectangleBorder).side.color,
        ),
        [
          AppTokens.brandPink,
          AppTokens.successStrong,
          AppTokens.successStrong,
          AppTokens.brandPink,
        ],
      );

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      final inventoryGrid = find.byType(GridView).at(1);
      final freshCard = tester.widget<Card>(
        find.ancestor(
          of: find.descendant(
            of: inventoryGrid,
            matching: find.text('Fresa Fresca'),
          ),
          matching: find.byType(Card),
        ),
      );
      final frozenCard = tester.widget<Card>(
        find.ancestor(
          of: find.descendant(
            of: inventoryGrid,
            matching: find.text('Fresa Congelada'),
          ),
          matching: find.byType(Card),
        ),
      );
      expect(
        (freshCard.shape! as RoundedRectangleBorder).side.color,
        AppTokens.successStrong,
      );
      expect(
        (frozenCard.shape! as RoundedRectangleBorder).side.color,
        theme.colorScheme.primary,
      );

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
