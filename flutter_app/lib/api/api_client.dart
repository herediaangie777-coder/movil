import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.detail,
    this.hasServerMessage = false,
  });

  final int statusCode;
  final String code;
  final String message;
  final String? detail;
  final bool hasServerMessage;

  @override
  String toString() => message;
}

class ApiUnavailableException implements Exception {
  const ApiUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

String? _formatErrorDetail(dynamic value) {
  if (value == null) return null;
  if (value is String) {
    final detail = value.trim();
    return detail.isEmpty ? null : detail;
  }
  if (value is Map) {
    return value.entries
        .map((entry) {
          final detail = _formatErrorDetail(entry.value);
          return detail == null ? null : '${entry.key}: $detail';
        })
        .whereType<String>()
        .join('\n');
  }
  if (value is Iterable) {
    return value.map(_formatErrorDetail).whereType<String>().join('\n');
  }
  return value.toString();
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
      final errorValue = decoded['error'];
      final errorBody =
          errorValue is Map<String, dynamic> ? errorValue : const {};
      final rawMessage = errorBody['message'] ??
          decoded['message'] ??
          (errorValue is String ? errorValue : null);
      final message = rawMessage?.toString().trim();
      final detailValues = <dynamic>[
        for (final entry in errorBody.entries)
          if (entry.key != 'code' && entry.key != 'message') entry.value,
        for (final entry in decoded.entries)
          if (entry.key != 'error' &&
              entry.key != 'code' &&
              entry.key != 'message')
            entry.value,
      ];
      final details = detailValues
          .map(_formatErrorDetail)
          .whereType<String>()
          .where((value) => value.isNotEmpty)
          .toSet()
          .join('\n');
      throw ApiException(
        statusCode: response.statusCode,
        code:
            (errorBody['code'] ?? decoded['code'])?.toString() ?? 'HTTP_ERROR',
        message: message == null || message.isEmpty
            ? 'Error del servidor (${response.statusCode}).'
            : message,
        detail: details.isEmpty ? null : details,
        hasServerMessage: message != null && message.isNotEmpty,
      );
    }
    return decoded;
  }

  void close() => _client.close();
}
