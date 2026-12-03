import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/api/api_client.dart';
import 'package:fresas_del_oriente/models/app_models.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';
import 'package:fresas_del_oriente/state/session_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('usa Render con prefijo /api y espera al cold start', () async {
    expect(ApiConfig.baseUri.scheme, 'https');
    expect(ApiConfig.baseUri.host, 'backend-2qp8.onrender.com');
    expect(ApiConfig.baseUri.path, '/api/');

    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test'),
      client: MockClient((request) async {
        expect(request.url.path, '/api/ping');
        return http.Response('{}', 200);
      }),
    );
    expect(client.timeout, greaterThanOrEqualTo(const Duration(seconds: 65)));
    await client.get('/ping');
    client.close();
  });

  test('usa Render por defecto en auth y en servicios API', () async {
    final paths = <String>[];
    final client = ApiClient(
      client: MockClient((request) async {
        paths.add(request.url.path);
        expect(request.url.scheme, 'https');
        expect(request.url.host, 'backend-2qp8.onrender.com');
        return http.Response('{}', 200);
      }),
    );

    await client.postPublic('/auth/login', {
      'correo': 'ana@example.com',
      'contrasenia': 'clave',
    });
    await client.postPublic('/auth/password/forgot', {
      'correo': 'ana@example.com',
    });
    await client.get('/dashboard');
    expect(paths, [
      '/api/auth/login',
      '/api/auth/password/forgot',
      '/api/dashboard',
    ]);
    client.close();
  });

  test('agrega token Bearer a las rutas protegidas', () async {
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        expect(request.url.path, '/api/dashboard');
        expect(request.headers['Authorization'], 'Bearer jwt-demo');
        return http.Response(
          jsonEncode({'stock': []}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    )..accessToken = 'jwt-demo';

    expect(await client.get('/dashboard'), {'stock': []});
    client.close();
  });

  test('las peticiones públicas no envían ni invalidan un token anterior',
      () async {
    var unauthorizedCallbackCalled = false;
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        expect(request.url.path, '/api/auth/password/forgot');
        expect(request.headers['Authorization'], isNull);
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'UNAUTHORIZED',
              'message': 'Autenticación requerida.',
            },
          }),
          401,
        );
      }),
    )
      ..accessToken = 'token-antiguo'
      ..onUnauthorized = () => unauthorizedCallbackCalled = true;

    await expectLater(
      client.postPublic(
        '/auth/password/forgot',
        {'correo': 'ana@example.com'},
      ),
      throwsA(isA<ApiException>()),
    );
    expect(client.accessToken, 'token-antiguo');
    expect(unauthorizedCallbackCalled, isFalse);
    client.close();
  });

  test('convierte errores HTTP del backend en errores tipados', () async {
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'INVALID_CREDENTIALS',
                'message': 'Correo o contraseña incorrectos.',
              },
            }),
            401,
            headers: {'content-type': 'application/json'},
          )),
    )..accessToken = 'token-expirado';

    await expectLater(
      client.post('/auth/login', {'correo': 'a', 'contrasenia': 'b'}),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having((error) => error.code, 'code', 'INVALID_CREDENTIALS'),
      ),
    );
    expect(client.accessToken, isNull);
    client.close();
  });

  test('conserva todos los campos extra de errores HTTP', () async {
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'BUSINESS_RULE_VIOLATION',
                'message': 'No se pudo registrar.',
                'details': {'saldo': 'Insuficiente.'},
                'errors': ['Revisa el lote.'],
              },
              'details': 'Detalle adicional.',
            }),
            400,
          )),
    );

    await expectLater(
      client.post('/produccion', {}),
      throwsA(
        isA<ApiException>()
            .having((error) => error.hasServerMessage, 'hasServerMessage', true)
            .having(
              (error) => error.detail,
              'detail',
              contains('saldo: Insuficiente.'),
            )
            .having(
              (error) => error.detail,
              'detail',
              contains('Revisa el lote.'),
            )
            .having(
              (error) => error.detail,
              'detail',
              contains('Detalle adicional.'),
            ),
      ),
    );
    client.close();
  });

  test('solo habilita credenciales demo cuando no hay respuesta del servidor',
      () async {
    final unreachableClient = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((_) async {
        throw http.ClientException('connection refused');
      }),
    );
    final offlineController = PosController(
      apiClient: unreachableClient,
      sessionStore: MemorySessionStore(),
    );

    expect(
      await offlineController.loginRemote('admin@fresas.co', 'Admin123'),
      isTrue,
    );
    expect(offlineController.isOfflineMode, isTrue);
    offlineController.dispose();

    final rejectedClient = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'INVALID_CREDENTIALS',
                'message': 'Correo o contraseña incorrectos.',
              },
            }),
            401,
            headers: {'content-type': 'application/json'},
          )),
    );
    final onlineController = PosController(apiClient: rejectedClient);
    await expectLater(
      onlineController.loginRemote('admin@fresas.co', 'Admin123'),
      throwsA(isA<ApiException>()),
    );
    expect(onlineController.isOfflineMode, isFalse);
    onlineController.dispose();
  });

  test('guarda la sesión autenticada y obtiene los datos del perfil', () async {
    final requests = <http.Request>[];
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode({
              'token': 'jwt-session',
              'usuario': {
                'id_usuario': 12,
                'id_rol': 2,
                'nombre': 'Ana',
                'apellido': 'Pérez',
                'correo': 'ana@example.com',
                'telefono': '3001234567',
                'rol': 'Vendedor de Mostrador',
              },
            }),
            200,
          );
        }
        if (request.method == 'PUT' && request.url.path == '/api/auth/me') {
          expect(request.headers['Authorization'], 'Bearer jwt-session');
          return http.Response(
            jsonEncode({
              'usuario': {
                'id_usuario': 12,
                'id_rol': 2,
                'nombre': 'Ana María',
                'apellido': 'Pérez',
                'correo': 'ana@example.com',
                'telefono': '3009998877',
                'rol': 'Vendedor de Mostrador',
              },
            }),
            200,
          );
        }
        if (request.method == 'GET' && request.url.path == '/api/auth/me') {
          expect(request.headers['Authorization'], 'Bearer jwt-session');
          return http.Response(
            jsonEncode({
              'usuario': {
                'id_usuario': 12,
                'id_rol': 2,
                'nombre': 'Ana María',
                'apellido': 'Pérez',
                'correo': 'ana@example.com',
                'telefono': '3009998877',
                'rol': 'Vendedor de Mostrador',
              },
            }),
            200,
          );
        }
        final payload = switch (request.url.path) {
          '/api/dashboard' => {
              'stock': <dynamic>[],
              'alertas_vencimiento': <dynamic>[]
            },
          '/api/productos' => {'productos': <dynamic>[]},
          '/api/lotes' => {'lotes': <dynamic>[]},
          '/api/clientes' => {'clientes': <dynamic>[]},
          '/api/ventas' => {'ventas': <dynamic>[]},
          '/api/produccion' => {'producciones': <dynamic>[]},
          _ => <String, dynamic>{},
        };
        expect(request.headers['Authorization'], 'Bearer jwt-session');
        return http.Response(jsonEncode(payload), 200);
      }),
    );
    final store = MemorySessionStore();
    final controller = PosController(apiClient: client, sessionStore: store);

    expect(await controller.loginRemote('ana@example.com', 'clave'), isTrue);
    expect(store.token, 'jwt-session');
    expect(store.user?.id, 12);
    expect(store.user?.name, 'Ana Pérez');
    expect(store.user?.surname, 'Pérez');
    expect(store.user?.phone, '3001234567');
    expect(store.user?.role, UserRole.seller);
    expect(
      requests.any((request) => request.url.path == '/api/dashboard'),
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
    await controller.updateProfile(
      name: 'Ana María',
      surname: 'Pérez',
      email: 'ana@example.com',
      phone: '3009998877',
    );
    expect(store.user?.firstName, 'Ana María');
    expect(store.user?.phone, '3009998877');

    await controller.restoreSession();
    expect(controller.currentUser?.email, 'ana@example.com');
    expect(controller.isOfflineMode, isFalse);

    await controller.logout();
    expect(store.token, isNull);
    expect(store.user, isNull);
    controller.dispose();
  });

  test('conecta registro y los tres pasos de recuperación a la API', () async {
    final paths = <String>[];
    final bodies = <Map<String, dynamic>>[];
    final client = ApiClient(
      baseUri: Uri.parse('https://api.fresas.test/api'),
      client: MockClient((request) async {
        paths.add(request.url.path);
        expect(request.headers['Authorization'], isNull);
        if (request.body.isNotEmpty) {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        final response = switch (request.url.path) {
          '/api/auth/password/verify' => {'reset_token': 'one-time-token'},
          _ => {'message': 'ok'},
        };
        return http.Response(jsonEncode(response), 200);
      }),
    );
    final controller = PosController(
      apiClient: client,
      sessionStore: MemorySessionStore(),
    )..api.accessToken = 'token-antiguo';

    await controller.register(
      name: 'Ana',
      surname: 'Pérez',
      email: 'ana@example.com',
      phone: '',
      password: 'secure-pass',
    );
    await controller.requestPasswordReset('ana@example.com');
    final resetToken = await controller.verifyPasswordResetCode(
      email: 'ana@example.com',
      code: '123456',
    );
    await controller.resetPassword(
      email: 'ana@example.com',
      resetToken: resetToken,
      password: 'new-secure-pass',
    );

    expect(paths, [
      '/api/auth/register',
      '/api/auth/password/forgot',
      '/api/auth/password/verify',
      '/api/auth/password/reset',
    ]);
    expect(bodies[0]['contrasenia'], 'secure-pass');
    expect(bodies.last['reset_token'], 'one-time-token');
    expect(client.accessToken, 'token-antiguo');
    controller.dispose();
  });
}
