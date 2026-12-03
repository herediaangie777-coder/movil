import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/screens/login_screen.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/state/session_store.dart';
import 'package:fresas_del_oriente/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('distingue error de conexión de credenciales incorrectas',
      (tester) async {
    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((_) async {
          throw http.ClientException('connection refused');
        }),
      ),
      sessionStore: MemorySessionStore(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LoginScreen(
          controller: controller,
          darkModeEnabled: false,
          onDarkModeChanged: (_) {},
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).first,
      'admin@fresas.co',
    );
    await tester.enterText(find.byType(TextFormField).last, 'Admin123*');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No se pudo conectar al servidor. Revisa tu conexión e inténtalo de nuevo.',
      ),
      findsOneWidget,
    );
    expect(find.text('Correo o contraseña incorrectos.'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('mantiene la espera de inicio de sesión sin texto técnico',
      (tester) async {
    final response = Completer<http.Response>();
    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((_) => response.future),
      ),
      sessionStore: MemorySessionStore(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LoginScreen(
          controller: controller,
          darkModeEnabled: false,
          onDarkModeChanged: (_) {},
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).first,
      'ana@example.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'clave-segura');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar sesión'));
    await tester.pump();

    expect(find.textContaining('Conectando con el servidor'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      find.text('Medellín, Antioquia · Colombia · 2026'),
      findsOneWidget,
    );

    response.complete(http.Response('{}', 401));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
      'el login abre y completa recuperación con código de seis dígitos',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requestPaths = <String>[];
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        requestPaths.add(request.url.path);
        final response = switch (request.url.path) {
          '/api/auth/password/verify' => {'reset_token': 'reset-token'},
          _ => {'message': 'ok'},
        };
        return http.Response(jsonEncode(response), 200);
      }),
    );
    final controller = PosController(
      apiClient: client,
      sessionStore: MemorySessionStore(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LoginScreen(
          controller: controller,
          darkModeEnabled: false,
          onDarkModeChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsWidgets);
    await tester.tap(find.text('¿Olvidaste tu clave?'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa usuario'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'ana@example.com');
    await tester.tap(find.widgetWithText(FilledButton, 'Recuperar clave'));
    await tester.pumpAndSettle();
    expect(find.text('Validar código'), findsOneWidget);
    expect(
      find.textContaining('Si el correo está registrado'),
      findsOneWidget,
    );
    expect(find.text('Código de 6 dígitos'), findsOneWidget);

    final pinFields = find.byType(TextField);
    expect(pinFields, findsNWidgets(6));
    for (var index = 0; index < 6; index++) {
      await tester.enterText(pinFields.at(index), '${index + 1}');
    }
    await tester.tap(find.text('Validar'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresar nueva contraseña'), findsOneWidget);

    final passwords = find.byType(TextFormField);
    await tester.enterText(passwords.at(0), 'new-password');
    await tester.enterText(passwords.at(1), 'new-password');
    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();

    expect(requestPaths, [
      '/api/auth/password/forgot',
      '/api/auth/password/verify',
      '/api/auth/password/reset',
    ]);
    expect(find.text('Contraseña actualizada. Inicia sesión.'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('presenta un error claro si el correo de recuperación falla',
      (tester) async {
    final controller = PosController(
      apiClient: ApiClient(
        client: MockClient((_) async => http.Response(
              jsonEncode({
                'error': {
                  'code': 'MAIL_DELIVERY_FAILED',
                  'message': 'No fue posible enviar el correo de recuperación.',
                },
              }),
              503,
            )),
      ),
      sessionStore: MemorySessionStore(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LoginScreen(
          controller: controller,
          darkModeEnabled: false,
          onDarkModeChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('¿Olvidaste tu clave?'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'ana@example.com',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Recuperar clave'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No se pudo enviar el correo de recuperación. Inténtalo de nuevo más tarde.',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
