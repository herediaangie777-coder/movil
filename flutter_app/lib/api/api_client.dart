import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
  });

  final int statusCode;
  final String code;
  final String message;

  @override
  String toString() => message;
}

class ApiUnavailableException implements Exception {
  const ApiUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

Uri _withApiPrefix(Uri uri) {
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  final apiPath = path.endsWith('/api') ? path : '$path/api';
  return uri.replace(path: '${apiPath.isEmpty ? '/api' : apiPath}/');
}

class ApiConfig {
  const ApiConfig._();

  static const defaultBaseUrl = 'https://backend-2qp8.onrender.com/api';
  static const String configuredBaseUrl =
      String.fromEnvironment('API_BASE_URL');

  static Uri get baseUri {
    final value =
        configuredBaseUrl.isNotEmpty ? configuredBaseUrl : defaultBaseUrl;
    return _withApiPrefix(Uri.parse(value));
  }
}

class ApiClient {
  ApiClient({
    http.Client? client,
    Uri? baseUri,
    this.timeout = const Duration(seconds: 75),
  })  : _client = client ?? http.Client(),
        _baseUri = _withApiPrefix(baseUri ?? ApiConfig.baseUri);

  final http.Client _client;
  final Uri _baseUri;
  final Duration timeout;
  String? accessToken;
  VoidCallback? onUnauthorized;

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    return _request(
      'GET',
      path,
      queryParameters: queryParameters,
    );
  }

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, dynamic>? body,
  ]) {
    return _request('POST', path, body: body);
  }

  Future<Map<String, dynamic>> postPublic(
    String path, [
    Map<String, dynamic>? body,
  ]) {
    return _request('POST', path, body: body, includeAuth: false);
  }

  Future<Map<String, dynamic>> put(
    String path, [
    Map<String, dynamic>? body,
  ]) {
    return _request('PUT', path, body: body);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Map<String, dynamic>? body,
    bool includeAuth = true,
  }) async {
    final relativePath = path.startsWith('/') ? path.substring(1) : path;
    final uri = _baseUri.resolve(relativePath).replace(
          queryParameters: queryParameters,
        );
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    final token = accessToken;
    if (includeAuth && token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    late final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(
              (streamedResponse) => http.Response.fromStream(streamedResponse))
          .timeout(timeout);
    } on http.ClientException catch (error) {
      throw ApiUnavailableException(
        'No fue posible conectar con el servidor: ${error.message}',
      );
    } on TimeoutException {
      throw const ApiUnavailableException(
        'El servidor de Render está tardando en responder; puede estar '
        'iniciando tras un periodo de inactividad. Inténtalo de nuevo.',
      );
    }

    if (includeAuth && response.statusCode == 401) {
      final hadToken = accessToken != null;
      accessToken = null;
      if (hadToken) onUnauthorized?.call();
    }
    final Map<String, dynamic> decoded;
    try {
      final value = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
      if (value is! Map<String, dynamic>) {
        throw const FormatException('La respuesta JSON no es un objeto.');
      }
      decoded = value;
    } on FormatException catch (error) {
      throw ApiException(
        statusCode: response.statusCode,
        code: 'INVALID_RESPONSE',
        message: 'Respuesta inválida del servidor: ${error.message}',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded['error'];
      final errorBody = error is Map<String, dynamic> ? error : const {};
      throw ApiException(
        statusCode: response.statusCode,
        code: errorBody['code']?.toString() ?? 'HTTP_ERROR',
        message: errorBody['message']?.toString() ??
            'Error del servidor (${response.statusCode}).',
      );
    }
    return decoded;
  }

  void close() => _client.close();
}
