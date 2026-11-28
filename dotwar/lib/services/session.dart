import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

const defaultEndpoint = String.fromEnvironment(
  'DOTWAR_ENDPOINT',
  defaultValue: 'https://parlingmap.ru/dotwar/api',
);

class Session extends ChangeNotifier {
  final settings = <String, dynamic>{};
  late File _settingsFile;
  late DotWarServer _local;
  late DotWarClient _device;
  late DotWarClient client;
  DotWarClient? _remote;
  Json? profile;
  bool loading = true;
  String? startupError;
  Timer? _connectionTimer;
  Future<bool>? _connectionProbe;
  Future<void> _writes = Future.value();
  bool _disposed = false;

  bool get dark => settings['dark'] == true;
  bool get online =>
      !loading && startupError == null && client.endpoint != null;
  String get label => profile?['name'] as String? ?? '';
  String get key => client.endpoint?.toString() ?? 'local';
  Json get _tokens => object(settings['tokens'] ?? {});

  Future<void> initialize() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _settingsFile = File('${dir.path}/dotwar-settings.json');
      _local = DotWarServer(file: File('${dir.path}/dotwar-local.json'));
      _device = DotWarClient.local(_local);
      client = _device;
      try {
        if (await _settingsFile.exists()) {
          settings.addAll(
            object(jsonDecode(await _settingsFile.readAsString())),
          );
        }
      } on FormatException {
        /* Restore default preferences. */
      }
      settings.remove('offline');
      await _local.load();
      final endpoint = Uri.tryParse(defaultEndpoint);
      if (endpoint != null &&
          endpoint.scheme == 'https' &&
          endpoint.host.isNotEmpty) {
        _remote = DotWarClient.network(endpoint);
      }
      if (!await connectOnline(interactive: true)) await _activateOffline();
      if (!_disposed) {
        _connectionTimer = Timer.periodic(
          const Duration(seconds: 10),
          (_) => unawaited(_refreshConnection()),
        );
      }
    } catch (error) {
      startupError = 'Не удалось открыть локальные данные: $error';
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<Json?> _restore(DotWarClient target) async {
    target.token = _tokens[target.endpoint?.toString() ?? 'local'] as String?;
    if (target.token == null) return null;
    try {
      return object((await target.call('/profile'))['profile']);
    } on ApiError catch (error) {
      if (error.status != 401) rethrow;
      target.token = null;
      return null;
    }
  }

  Future<void> _activateOffline() async {
    var localProfile = await _restore(_device);
    if (localProfile == null) {
      final knownName = settings['lastOnlineName'] as String?;
      final guest = await _local.startDeviceSession(
        knownName == null || knownName.isEmpty ? 'Игрок 1' : knownName,
        settings['deviceProfileId'] as String?,
      );
      _device.token = guest['token'] as String;
      localProfile = object(guest['profile']);
      final tokens = _tokens..['local'] = _device.token;
      settings['tokens'] = tokens;
      settings['deviceProfileId'] = localProfile['id'];
      await _persist();
    }
    if (_disposed) return;
    client = _device;
    profile = localProfile;
    _notify();
  }

  Future<bool> connectOnline({bool interactive = false}) async {
    final remote = _remote;
    if (remote == null || _disposed) return false;
    if (client == remote) return true;
    if (_connectionProbe case final Future<bool> pending) {
      final result = await pending;
      if (result || !interactive) return result;
    }
    final request = _probe(remote, interactive: interactive);
    _connectionProbe = request;
    try {
      return await request;
    } finally {
      if (identical(_connectionProbe, request)) _connectionProbe = null;
    }
  }

  Future<bool> _probe(DotWarClient remote, {required bool interactive}) async {
    // Keep an offline player on their current screen if they have not signed
    // in online yet. Online-only actions explicitly request a connection.
    if (!interactive && _tokens[remote.endpoint.toString()] == null) {
      return false;
    }
    try {
      final health = await remote.call('/health');
      if (health['service'] != 'DotWar' ||
          health['protocol'] != 1 ||
          health['lan'] == true) {
        return false;
      }
      final remoteProfile = await _restore(remote);
      if (_disposed || !interactive && remoteProfile == null) return false;
      client = remote;
      profile = remoteProfile;
      _rememberName();
      _notify();
      return true;
    } on ApiError {
      return false;
    }
  }

  Future<void> _refreshConnection() async {
    if (_disposed || loading) return;
    try {
      final remote = _remote;
      if (remote == null) return;
      if (client == remote) {
        try {
          await remote.call('/health');
        } on ApiError {
          if (!_disposed && client == remote) await _activateOffline();
        }
      } else {
        await connectOnline();
      }
    } on FileSystemException {
      // A failed write shouldn't interrupt a game or strand the current page.
    }
  }

  void _rememberName() {
    if (client.endpoint != null && label.isNotEmpty) {
      settings['lastOnlineName'] = label;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _persist() {
    final snapshot = jsonEncode(settings);
    final save = _writes.then((_) async {
      await _settingsFile.parent.create(recursive: true);
      final pending = File('${_settingsFile.path}.tmp');
      await pending.writeAsString(snapshot, flush: true);
      await pending.rename(_settingsFile.path);
    });
    _writes = save.catchError((Object _) {});
    return save;
  }

  Future<void> toggleTheme() async {
    settings['dark'] = !dark;
    _notify();
    await _persist();
  }

  Future<String?> authenticate(String route, Json data) async {
    final target = client;
    final credentials = await target.call(route, data);
    target.token = credentials['token'] as String;
    final tokens = _tokens
      ..[target.endpoint?.toString() ?? 'local'] = target.token;
    settings['tokens'] = tokens;
    if (client == target) profile = object(credentials['profile']);
    _rememberName();
    await _persist();
    _notify();
    return credentials['recovery'] as String?;
  }

  Future<void> saveProfile(
    String name,
    String avatar,
    bool allowInvites,
  ) async {
    final target = client;
    final response = await target.call('/profile/save', {
      'name': name,
      'avatar': avatar,
      'allowInvites': allowInvites,
    });
    if (client != target) return;
    profile = object(response['profile']);
    _rememberName();
    await _persist();
    _notify();
  }

  Future<void> refreshProfile() async {
    final target = client;
    final response = await target.call('/profile');
    if (client == target) {
      profile = object(response['profile']);
      _notify();
    }
  }

  Future<void> recordLocalGame(Json data) async {
    final target = client;
    try {
      await target.call('/history/local', data);
    } on ApiError catch (error) {
      if (target.endpoint == null || error.status < 500) rethrow;
      if (client == target) await _activateOffline();
      await _device.call('/history/local', data);
    }
  }

  Future<void> logout() async {
    final target = client;
    try {
      if (target.token != null) await target.call('/logout');
    } on ApiError {
      /* Clear the local session even without a network. */
    }
    final tokens = _tokens..remove(target.endpoint?.toString() ?? 'local');
    settings['tokens'] = tokens;
    target.token = null;
    if (client == target) profile = null;
    await _persist();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectionTimer?.cancel();
    _remote?.close();
    super.dispose();
  }
}
