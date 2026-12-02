import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/app_models.dart';

abstract interface class SessionStore {
  Future<String?> readToken();
  Future<DemoUser?> readUser();
  Future<void> save(String token, DemoUser user);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _tokenKey = 'fresas.access_token';
  static const _userKey = 'fresas.authenticated_user';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() => _storage.read(key: _tokenKey);

  @override
  Future<DemoUser?> readUser() async {
    final value = await _storage.read(key: _userKey);
    if (value == null) return null;
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('El perfil guardado no es válido.');
    }
    return _userFromJson(decoded);
  }

  @override
  Future<void> save(String token, DemoUser user) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _userKey, value: jsonEncode(_userToJson(user)));
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }

  Map<String, Object?> _userToJson(DemoUser user) => {
        'id': user.id,
        'firstName': user.firstName,
        'name': user.name,
        'surname': user.surname,
        'email': user.email,
        'phone': user.phone,
        'role': user.apiRoleName,
      };

  DemoUser _userFromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final email = json['email'];
    final roleName = json['role'];
    if (name is! String || email is! String || roleName is! String) {
      throw const FormatException('El perfil guardado está incompleto.');
    }
    return DemoUser(
      id: json['id'] is int ? json['id'] as int : null,
      firstName:
          json['firstName'] is String ? json['firstName'] as String : null,
      name: name,
      surname: json['surname'] is String ? json['surname'] as String : '',
      email: email,
      phone: json['phone'] is String ? json['phone'] as String : '',
      password: '',
      role: userRoleFromApi(roleName),
      roleName: roleName,
    );
  }
}

class MemorySessionStore implements SessionStore {
  String? token;
  DemoUser? user;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<DemoUser?> readUser() async => user;

  @override
  Future<void> save(String token, DemoUser user) async {
    this.token = token;
    this.user = user;
  }

  @override
  Future<void> clear() async {
    token = null;
    user = null;
  }
}
