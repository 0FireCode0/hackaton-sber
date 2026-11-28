import 'dart:convert';
import 'dart:io';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

const defaultEndpoint = String.fromEnvironment(
  'DOTWAR_ENDPOINT',
  defaultValue: '',
);

class Session extends ChangeNotifier {
  final settings = <String, dynamic>{};
  late File _settingsFile;
  late DotWarServer _local;
  late DotWarClient client;
  Json? profile;
  bool loading = true;
  String? startupError;
  bool get dark => settings['dark'] == true;
  bool get online => client.endpoint != null;
  String get endpoint => settings['endpoint'] as String? ?? defaultEndpoint;
  String get label => profile?['name'] as String? ?? '';
  bool get configured => endpoint.isNotEmpty;
  bool get forceOffline => settings['offline'] == true;
  String get key => client.endpoint?.toString() ?? 'local';

  Future<void> initialize() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _settingsFile = File('${dir.path}/dotwar-settings.json');
      _local = DotWarServer(file: File('${dir.path}/dotwar-local.json'));
      client = DotWarClient.local(_local);
      try {
        if (await _settingsFile.exists()) {
          settings.addAll(
            object(jsonDecode(await _settingsFile.readAsString())),
          );
        }
      } on FormatException {
        /* Rebuild default display preferences. */
      }
      await _local.load();
      if (configured && !forceOffline) {
        try {
          await _connect(endpoint, restore: true);
        } on ApiError {
          await _restore();
        }
      } else {
        await _restore();
      }
    } catch (error) {
      startupError = 'Не удалось открыть локальные данные: $error';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _restore() async {
    final tokens = settings['tokens'] as Map? ?? {};
    client.token = tokens[key] as String?;
    profile = null;
    if (client.token != null) {
      try {
        profile = object((await client.call('/profile'))['profile']);
      } on ApiError catch (error) {
        if (error.status != 401) rethrow;
        client.token = null;
      }
    }
  }

  Future<void> _persist() async {
    await _settingsFile.parent.create(recursive: true);
    await _settingsFile.writeAsString(jsonEncode(settings), flush: true);
  }

  Future<void> toggleTheme() async {
    settings['dark'] = !dark;
    notifyListeners();
    await _persist();
  }

  Uri _verifiedEndpoint(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const ApiError('Укажите HTTPS-адрес сервера');
    }
    return uri;
  }

  Future<void> _connect(String text, {bool restore = false}) async {
    final next = DotWarClient.network(_verifiedEndpoint(text));
    try {
      final health = await next.call('/health');
      if (health['service'] != 'DotWar' ||
          health['protocol'] != 1 ||
          health['lan'] == true) {
        throw const ApiError('Этот сервер не поддерживает онлайн-игру DotWar');
      }
    } catch (_) {
      next.close();
      rethrow;
    }
    final previous = client;
    final previousProfile = profile;
    client = next;
    try {
      await _restore();
    } catch (_) {
      client = previous;
      profile = previousProfile;
      next.close();
      rethrow;
    }
    previous.close();
    if (!restore) {
      settings['endpoint'] = text.trim();
      settings['offline'] = false;
      await _persist();
      notifyListeners();
    }
  }

  Future<void> enableOnline(String text) => _connect(text);

  Future<void> offline() async {
    client.close();
    client = DotWarClient.local(_local);
    settings['offline'] = true;
    await _restore();
    await _persist();
    notifyListeners();
  }

  Future<String?> authenticate(String route, Json data) async {
    final credentials = await client.call(route, data);
    client.token = credentials['token'] as String;
    profile = object(credentials['profile']);
    final tokens = object(settings['tokens'] ?? {});
    tokens[key] = client.token;
    settings['tokens'] = tokens;
    await _persist();
    notifyListeners();
    return credentials['recovery'] as String?;
  }

  Future<void> saveProfile(
    String name,
    String avatar,
    bool allowInvites,
  ) async {
    final response = await client.call('/profile/save', {
      'name': name,
      'avatar': avatar,
      'allowInvites': allowInvites,
    });
    profile = object(response['profile']);
    notifyListeners();
  }

  Future<void> refreshProfile() async {
    profile = object((await client.call('/profile'))['profile']);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await client.call('/logout');
    } on ApiError {
      /* Clear the local session even if offline. */
    }
    final tokens = object(settings['tokens'] ?? {});
    tokens.remove(key);
    settings['tokens'] = tokens;
    client.token = null;
    profile = null;
    await _persist();
    notifyListeners();
  }
}
