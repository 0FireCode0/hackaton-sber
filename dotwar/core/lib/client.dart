import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'server.dart';

class DotWarClient {
  DotWarClient.local(this.local) : endpoint = null;
  DotWarClient.network(this.endpoint) : local = null {
    if (endpoint?.scheme == 'https') {
      // The connection deadline includes the TLS handshake, not just TCP.
      _http.connectionTimeout = const Duration(seconds: 10);
    }
  }
  final DotWarServer? local;
  final Uri? endpoint;
  String? token;
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 4);

  Future<Json> call(String route, [Json data = const {}]) async {
    final authorization = token;
    final localServer = local;
    if (localServer != null)
      return localServer.dispatch(route, data, authorization);
    final api = endpoint!;
    final path = api.path.endsWith('/')
        ? api.path.substring(0, api.path.length - 1)
        : api.path;
    final url = api.replace(path: '$path$route');
    try {
      final request = await _http
          .openUrl(route == '/health' ? 'GET' : 'POST', url)
          .timeout(
            api.scheme == 'https'
                ? const Duration(seconds: 12)
                : const Duration(seconds: 6),
          );
      request.followRedirects = false;
      if (authorization != null)
        request.headers.set('authorization', 'Bearer $authorization');
      if (route != '/health') {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(data));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      Json json;
      try {
        json = object(jsonDecode(text));
      } on FormatException {
        throw const ApiError('Сервер вернул неожиданный ответ', 502);
      }
      if (response.statusCode >= 300)
        throw ApiError(
          json['error'] as String? ?? 'Сервер недоступен',
          response.statusCode,
        );
      return json;
    } on SocketException {
      throw const ApiError('Нет связи с сервером', 503);
    } on HttpException {
      throw const ApiError('Нет связи с сервером', 503);
    } on HandshakeException {
      throw const ApiError('Не удалось установить защищённое соединение', 503);
    } on TimeoutException {
      throw const ApiError('Сервер не ответил вовремя', 504);
    }
  }

  void close() => _http.close(force: true);
}
