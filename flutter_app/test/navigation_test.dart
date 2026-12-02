import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/screens/home_screen.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';
import 'package:fresas_del_oriente/widgets/common_widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('muestra solo los cuatro destinos y permite abrir Perfil',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
    controller.login('admin@fresas.co', 'Admin123');
    var darkModeChanged = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: HomeScreen(
          controller: controller,
          darkModeEnabled: false,
          onDarkModeChanged: (enabled) => darkModeChanged = enabled,
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.freshStockCritical = true;
    controller.expiryAlerts = [
      {
        'presentacion': 'Bandeja de fresa',
        'numero_lote': 'LOT-2401',
        'cantidad_disponible': 2,
        'unidad_medida': 'bandejas',
        'fecha_vencimiento': '2026-12-04',
      },
    ];
    controller.notifyListeners();
    await tester.pumpAndSettle();

    final navigation = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(
      navigation.destinations
          .cast<NavigationDestination>()
          .map((destination) => destination.label),
      ['Home', 'Producción', 'Ventas', 'Perfil'],
    );
    expect(
      (navigation.destinations[1] as NavigationDestination).icon,
      isA<RadialProductionIcon>(),
    );
    expect(
      ((navigation.destinations[2] as NavigationDestination).icon as Icon).icon,
      Icons.shopping_cart_outlined,
    );
    expect(navigation.selectedIndex, 0);
    expect(find.text('Fresas del Oriente'), findsOneWidget);
    expect(find.byTooltip('2 alertas activas'), findsOneWidget);

    await tester.tap(find.byTooltip('2 alertas activas'));
    await tester.pumpAndSettle();
    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('Stock fresco crítico'), findsOneWidget);
    expect(find.text('Bandeja de fresa'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(
      find.text('Consulta y actualiza tus datos personales.'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Cerrar sesión'), findsOneWidget);
    await tester.tap(find.text('Oscuro'));
    expect(darkModeChanged, isTrue);
    await tester.tap(find.byTooltip('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(controller.currentUser, isNull);

    controller.dispose();
  });
}
