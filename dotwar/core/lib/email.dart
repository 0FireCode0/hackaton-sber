import 'dart:convert';
import 'dart:io';

Future<void> Function(String, String)? emailCodeSender(
  Map<String, String> env,
) {
  final key = env['DOTWAR_RESEND_API_KEY']?.trim();
  final from = env['DOTWAR_MAIL_FROM']?.trim();
  if (key == null || key.isEmpty || from == null || from.isEmpty) return null;

  const timeout = Duration(seconds: 2);
  final client = HttpClient()..connectionTimeout = timeout;
  final endpoint = Uri.https('api.resend.com', '/emails');
  return (address, code) async {
    final request = await client.postUrl(endpoint).timeout(timeout);
    try {
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $key')
        ..contentType = ContentType.json;
      request.write(jsonEncode({
        'from': from,
        'to': [address],
        'subject': 'DotWar: подтверждение почты',
        'text': 'Код подтверждения DotWar: $code\n\n'
            'Код действует 10 минут. Если вы не запрашивали код, '
            'проигнорируйте письмо.',
      }));
      final response = await request.close().timeout(timeout);
      await response.drain<void>().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Resend: HTTP ${response.statusCode}');
      }
    } catch (_) {
      request.abort();
      rethrow;
    }
  };
}
