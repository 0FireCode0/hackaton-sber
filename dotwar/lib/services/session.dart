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
  String? _onlineError;
  bool _refreshingConnection = false;
  Timer? _connectionTimer;
  Future<bool>? _connectionProbe;
  Future<Json>? _deviceProbe;
  Future<void> _writes = Future.value();
  bool _disposed = false;

  bool get dark => settings['dark'] == true;
  bool get online =>
      !loading && startupError == null && client.endpoint != null;
  String? get onlineError => _onlineError;
  String get label => profile?['name'] as String? ?? '';
  String get key => client.endpoint?.toString() ?? 'local';
  Json get _tokens => object(settings['tokens'] ?? {});
  String? _storedToken(String key) =>
      (settings['tokens'] as Map?)?[key] as String?;

  String? get _historyOwner {
    final endpoint = _remote?.endpoint;
    final owner = settings['onlineHistoryOwner'] as String?;
    if (endpoint == null ||
        owner == null ||
        !owner.startsWith('$endpoint#') ||
        _storedToken(endpoint.toString()) == null) {
      return null;
    }
    return owner;
  }

  bool _rememberHistoryOwner(DotWarClient target, Json? account) {
    if (target != _remote || account == null) return false;
    final owner = '${target.endpoint}#${account['id']}';
    if (settings['onlineHistoryOwner'] == owner) return false;
    settings['onlineHistoryOwner'] = owner;
    return true;
  }

  DotWarClient? _historyRemote(String? owner) {
    final remote = _remote;
    if (_disposed ||
        owner == null ||
        owner != _historyOwner ||
        remote == null ||
        client != remote ||
        remote.token == null ||
        remote.token != _storedToken(remote.endpoint.toString())) {
      return null;
    }
    return remote;
  }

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
    target.token = _storedToken(target.endpoint?.toString() ?? 'local');
    if (target.token == null) return null;
    try {
      return object((await target.call('/profile'))['profile']);
    } on ApiError catch (error) {
      if (error.status != 401) rethrow;
      target.token = null;
      return null;
    }
  }

  Future<Json> _deviceProfile() async {
    if (_deviceProbe case final Future<Json> pending) return pending;
    final request = _restoreDeviceProfile();
    _deviceProbe = request;
    try {
      return await request;
    } finally {
      _deviceProbe = null;
    }
  }

  Future<Json> _restoreDeviceProfile() async {
    final existing = await _restore(_device);
    if (existing != null) return existing;
    final knownName = settings['lastOnlineName'] as String?;
    final guest = await _local.startDeviceSession(
      knownName == null || knownName.isEmpty ? 'Игрок 1' : knownName,
      settings['deviceProfileId'] as String?,
    );
    _device.token = guest['token'] as String;
    final localProfile = object(guest['profile']);
    settings['tokens'] = _tokens..['local'] = _device.token;
    settings['deviceProfileId'] = localProfile['id'];
    await _persist();
    return localProfile;
  }

  Future<void> _activateOffline() async {
    final localProfile = await _deviceProfile();
    if (_disposed) return;
    client = _device;
    profile = localProfile;
    _notify();
  }

  Future<bool> connectOnline({bool interactive = false}) async {
    final remote = _remote;
    if (_disposed) return false;
    if (remote == null) {
      _onlineError = 'Адрес онлайн-сервера не настроен или не использует HTTPS';
      return false;
    }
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
    final endpoint = remote.endpoint.toString();
    if (!interactive && _storedToken(endpoint) == null) {
      return false;
    }
    try {
      final health = await remote.call('/health');
      if (health['service'] != 'DotWar' ||
          health['protocol'] != 1 ||
          health['lan'] == true) {
        _onlineError = 'Сервер не поддерживает протокол онлайн-игры';
        return false;
      }
      final token = _storedToken(endpoint);
      final remoteProfile = await _restore(remote);
      if (_disposed ||
          token != _storedToken(endpoint) ||
          !interactive && remoteProfile == null) {
        return false;
      }
      client = remote;
      _onlineError = null;
      profile = remoteProfile;
      _rememberName();
      if (_rememberHistoryOwner(remote, remoteProfile)) await _persist();
      _notify();
      _syncHistoryOnConnect();
      return true;
    } on ApiError catch (error) {
      _onlineError = error.message;
      return false;
    }
  }

  Future<void> _refreshConnection() async {
    if (_disposed || loading || _refreshingConnection) return;
    _refreshingConnection = true;
    try {
      final remote = _remote;
      if (remote == null) return;
      if (client == remote) {
        try {
          await remote.call('/health');
        } on ApiError catch (error) {
          if (!_disposed && client == remote) {
            _onlineError = error.message;
            await _activateOffline();
          }
        }
      } else {
        await connectOnline();
      }
    } on FileSystemException {
      // A failed write shouldn't interrupt a game or strand the current page.
    } finally {
      _refreshingConnection = false;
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
    final account = object(credentials['profile']);
    if (client == target) profile = account;
    _rememberHistoryOwner(target, account);
    _rememberName();
    await _persist();
    _notify();
    if (target == _remote) _syncHistoryOnConnect();
    return credentials['recovery'] as String?;
  }

  Future<void> saveProfile(
    String name,
    String avatar,
    bool allowInvites, {
    String? bio,
  }) async {
    final target = client;
    final token = target.token;
    final Object? accountId = profile?['id'];
    final response = await target.call('/profile/save', {
      'name': name,
      'avatar': avatar,
      'allowInvites': allowInvites,
      'bio': ?bio,
    });
    if (!_isCurrentAccount(target, token, accountId)) return;
    profile = object(response['profile']);
    _rememberName();
    await _persist();
    _notify();
  }

  bool _isCurrentAccount(
    DotWarClient target,
    String? token,
    Object? accountId,
  ) =>
      !_disposed &&
      identical(client, target) &&
      target.token == token &&
      profile?['id'] == accountId;

  Future<void> refreshProfile() async {
    if (_disposed) return;
    final target = client;
    final token = target.token;
    final Object? accountId = profile?['id'];
    final response = await target.call('/profile');
    if (!_isCurrentAccount(target, token, accountId)) return;
    final updated = object(response['profile']);
    if (accountId != null && updated['id'] != accountId) return;
    profile = updated;
    _notify();
  }

  Future<void> _refreshAfterHistoryWrite() async {
    try {
      await refreshProfile();
    } catch (_) {
      // The match is already saved; the profile can refresh when opened.
    }
  }

  Future<Json> _callDeviceHistory(String route, Json data, String? owner) async {
    Future<Json> call() => _local.dispatch(
      route,
      data,
      _device.token,
      localHistoryOwner: owner,
    );
    try {
      return await call();
    } on ApiError catch (error) {
      if (error.status != 401) rethrow;
      await _deviceProfile();
      return call();
    }
  }

  Future<List<Json>> _deviceHistory(String? owner) async =>
      ((await _callDeviceHistory('/history', {}, owner))['history'] as List)
          .cast<Json>()
          .toList();

  Future<void> _uploadHistory(String owner, Iterable<Json> records) async {
    final remote = _historyRemote(owner);
    if (remote == null) return;
    final token = remote.token;
    final Object? accountId = profile?['id'];
    var uploaded = false;
    for (final record in records) {
      if (_historyRemote(owner) != remote ||
          !_isCurrentAccount(remote, token, accountId)) {
        break;
      }
      try {
        await remote.call('/history/local', record);
        uploaded = true;
      } on ApiError catch (error) {
        // These games are already durable on this device. Reconcile again when
        // the account reconnects or its history is read.
        if (error.status == 401 || error.status >= 500) break;
      }
    }
    if (uploaded &&
        _historyRemote(owner) == remote &&
        _isCurrentAccount(remote, token, accountId)) {
      await _refreshAfterHistoryWrite();
    }
  }

  void _syncHistoryOnConnect() {
    final owner = _historyOwner;
    if (owner == null ||
        _storedToken('local') == null && settings['deviceProfileId'] == null) {
      return;
    }
    unawaited(_syncAfterConnect(owner));
  }

  Future<void> _syncAfterConnect(String owner) async {
    try {
      final local = await _deviceHistory(owner);
      final remote = _historyRemote(owner);
      if (local.isEmpty || remote == null) return;
      final result = await remote.call('/history');
      final ids = {for (final item in result['history'] as List) item['id']};
      await _uploadHistory(owner, local.where((item) => !ids.contains(item['id'])));
    } on ApiError {
      // The account will reconcile next time it reads history.
    } on FileSystemException {
      // Leave the existing archive intact if device credentials cannot be saved.
    }
  }

  Future<Json> loadHistory() async {
    final owner = _historyOwner;
    final offline = client == _device;
    final device = offline ? await _deviceHistory(null) : const <Json>[];
    final scoped = owner == null ? const <Json>[] : await _deviceHistory(owner);
    final remote = _historyRemote(owner);
    List<Json> canonical = const [];
    String? notice;
    if (owner != null) {
      if (remote == null) {
        notice = 'Сервер недоступен. Показана история на этом устройстве.';
      } else {
        try {
          canonical = ((await remote.call('/history'))['history'] as List)
              .cast<Json>();
        } on ApiError catch (error) {
          notice = '${error.message}. Показана история на этом устройстве.';
        }
      }
    }
    if (owner != _historyOwner || offline != (client == _device)) {
      return loadHistory();
    }
    final byId = <String, Json>{
      for (final item in device) item['id'] as String: item,
      for (final item in scoped) item['id'] as String: item,
      for (final item in canonical) item['id'] as String: item,
    };
    if (owner != null && remote != null && notice == null) {
      final ids = {for (final item in canonical) item['id']};
      unawaited(_uploadHistory(
        owner,
        scoped.where((item) => !ids.contains(item['id'])),
      ));
    }
    final sorted = [
      for (final item in byId.values)
        (
          DateTime.tryParse(item['time'] as String? ?? '')
                  ?.microsecondsSinceEpoch ??
              0,
          item,
        ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return {
      'history': [for (final entry in sorted) entry.$2],
      if (notice != null) 'notice': notice,
    };
  }

  Future<void> Function(Json) captureLocalGameRecorder() {
    final owner = _historyOwner;
    final Object? accountId = profile?['id'];
    return (data) => _recordLocalGame(data, owner, accountId);
  }

  Future<void> _recordLocalGame(Json data, String? owner, Object? accountId) async {
    final record = {
      ...data,
      'time': data['time'] ?? DateTime.now().toUtc().toIso8601String(),
    };
    await _callDeviceHistory('/history/local', record, owner);
    if (owner != null) {
      await _uploadHistory(owner, [record]);
    } else if (!_disposed && client == _device && profile?['id'] == accountId) {
      await _refreshAfterHistoryWrite();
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
    final remote = _remote;
    if (remote != null) {
      tokens.remove(remote.endpoint.toString());
      remote.token = null;
    }
    settings['tokens'] = tokens;
    settings.remove('onlineHistoryOwner');
    target.token = null;
    if (client == target || client == remote) profile = null;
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
