import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'game.dart';

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  const ApiError(this.message, [this.status = 400]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

const _initialMmr = 100;
const _ranks = [
  (0, 'Рекрут'),
  (201, 'Рыцарь'),
  (401, 'Легенда'),
  (601, 'Властелин'),
  (801, 'Титан'),
];

int _rankIndex(int mmr) => _ranks.lastIndexWhere((rank) => rank.$1 <= mmr);
String rankOf(int mmr) => _ranks[max(0, _rankIndex(mmr))].$2;

String? _matchMode(Object? mode) => switch (mode) {
  'single' || 'Игра с ботом' || 'На одном устройстве' => 'single',
  'lan' || 'Локальная сеть' => 'lan',
  'online' || 'Интернет' => 'online',
  _ => null,
};

String _result(Game game, int player) {
  final winners = game.winners;
  if (!winners.contains(player)) return 'loss';
  return winners.length == 1 ? 'win' : 'draw';
}

String? _archivedResult(Map game, int player) {
  try {
    final snapshot = Game.fromJson(object(game));
    return snapshot.finished ? _result(snapshot, player) : null;
  } on GameRule {
    return null;
  } on ArgumentError {
    return null;
  } on TypeError {
    return null;
  }
}

Json object(Object? value) => Map<String, dynamic>.from(value as Map);

class DotWarServer {
  DotWarServer({this.file, this.lanOnly = false});

  final File? file;
  final bool lanOnly;
  final _secure = Random.secure();
  final _accounts = <String, Json>{};
  final _rooms = <String, Json>{};
  final _games = <String, Game>{};
  final _sessions = <String, (String, DateTime)>{};
  final _lastActive = <String, DateTime>{};
  final _rate = <String, List<DateTime>>{};
  Future<void> _writes = Future.value();
  HttpServer? _http;
  int? get port => _http?.port;

  Future<void> load() async {
    final dataFile = file;
    if (dataFile == null || !await dataFile.exists()) return;
    final data = object(jsonDecode(await dataFile.readAsString()));
    _accounts.addAll(
      object(data['accounts']).map((k, v) => MapEntry(k, object(v))),
    );
    _rooms.addAll(
      object(data['rooms'] ?? {}).map((k, v) => MapEntry(k, object(v))),
    );
    _games.addAll(
      object(
        data['games'] ?? {},
      ).map((k, v) => MapEntry(k, Game.fromJson(object(v)))),
    );
    for (final entry in object(data['sessions'] ?? {}).entries) {
      final raw = entry.value as List;
      final expiry = DateTime.fromMillisecondsSinceEpoch(raw[1] as int);
      if (expiry.isAfter(DateTime.now()) && _accounts.containsKey(raw[0])) {
        _sessions[entry.key] = (raw[0] as String, expiry);
      }
    }
  }

  Future<void> _save() {
    final dataFile = file;
    if (dataFile == null) return Future.value();
    final snapshot = jsonEncode({
      'accounts': _accounts,
      'rooms': _rooms,
      'games': _games.map((k, v) => MapEntry(k, v.toJson())),
      'sessions': _sessions.map(
        (key, value) =>
            MapEntry(key, [value.$1, value.$2.millisecondsSinceEpoch]),
      ),
    });
    final revision = _writes.then((_) async {
      await dataFile.parent.create(recursive: true);
      final pending = File('${dataFile.path}.tmp');
      await pending.writeAsString(snapshot, flush: true);
      await pending.rename(dataFile.path);
    });
    _writes = revision.catchError((Object error) {
      stderr.writeln('DotWar storage: $error');
    });
    return revision;
  }

  String _code(int length) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(
      length,
      (_) => chars[_secure.nextInt(chars.length)],
    ).join();
  }

  String _id(Map<String, dynamic> existing, [int length = 8]) {
    var id = _code(length);
    while (existing.containsKey(id)) {
      id = _code(length);
    }
    return id;
  }

  String _digest(String value) => sha256.convert(utf8.encode(value)).toString();

  Future<String> _derive(String secret, String salt) async {
    final mac = Hmac(sha256, utf8.encode(secret));
    var block = mac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
    final digest = Uint8List.fromList(block);
    for (var i = 1; i < 210000; i++) {
      block = mac.convert(block).bytes;
      for (var j = 0; j < digest.length; j++) {
        digest[j] ^= block[j];
      }
      if (i % 12000 == 0) await Future<void>.delayed(Duration.zero);
    }
    return base64Encode(digest);
  }

  bool _same(String a, String b) {
    var difference = a.length ^ b.length;
    for (var i = 0; i < min(a.length, b.length); i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  Json _account(
    String id,
    String login,
    String email,
    String salt,
    String hash,
    String recovery,
  ) => {
    'id': id,
    'login': login,
    'email': email,
    'salt': salt,
    'hash': hash,
    'recovery': recovery,
    'name': '',
    'avatar': '',
    'bio': '',
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'allowInvites': true,
    'mmr': _initialMmr,
    'friends': <String>[],
    'pending': <String>[],
    'invites': <Json>[],
    'history': <Json>[],
  };

  Json _session(Json account) {
    final token = _code(48);
    final now = DateTime.now();
    _sessions.removeWhere((_, session) => session.$2.isBefore(now));
    _sessions[_digest(token)] = (
      account['id'] as String,
      now.add(const Duration(days: 30)),
    );
    _lastActive[account['id'] as String] = now;
    account['lastSeenAt'] = now.toUtc().toIso8601String();
    return {'token': token, 'profile': _profile(account)};
  }

  // Called directly by the app's private on-device store. There is no HTTP
  // route that can create a device identity on a remote server.
  Future<Json> startDeviceSession(String name, String? previousId) async {
    final id = previousId != null && _accounts.containsKey(previousId)
        ? previousId
        : _id(_accounts);
    final account = _accounts.putIfAbsent(
      id,
      () => _account(id, id.toLowerCase(), '', '', '', '')..['name'] = name,
    );
    final session = _session(account);
    await _save();
    return session;
  }

  Json _authenticated(String? token) {
    final session = token == null || token.length != 48
        ? null
        : _sessions[_digest(token)];
    if (session == null || !session.$2.isAfter(DateTime.now()))
      throw const ApiError('Войдите в аккаунт', 401);
    return _accounts[session.$1]!;
  }

  List<Json> _rating() =>
      _accounts.values.where((a) => a['name'] != '').toList()..sort((a, b) {
        final order = (b['mmr'] as int).compareTo(a['mmr'] as int);
        return order == 0
            ? (a['id'] as String).compareTo(b['id'] as String)
            : order;
      });

  String _displayName(Json account) => account['name'] == ''
      ? account['login'] as String
      : account['name'] as String;

  bool _online(String id, DateTime now) =>
      _lastActive[id]?.isAfter(now.subtract(const Duration(seconds: 30))) ??
      false;

  Json _public(Json account, {int? place}) {
    final id = account['id'];
    final mmr = account['mmr'] as int;
    if (place == null && mmr > 800 && account['name'] != '')
      place = _rating().indexWhere((a) => a['id'] == id) + 1;
    return {
      'id': id,
      'login': account['login'],
      'name': account['name'],
      'username': _displayName(account),
      'avatar': account['avatar'],
      'mmr': mmr,
      'rank': rankOf(mmr),
      if (place != null) 'place': place,
    };
  }

  Json _profile(Json account, [String? localHistoryOwner]) {
    final id = account['id'] as String;
    final mmr = account['mmr'] as int;
    final rank = max(0, _rankIndex(mmr));
    final next = rank + 1 < _ranks.length ? _ranks[rank + 1] : null;
    final place = account['name'] == '' ? null : _rating().indexOf(account) + 1;
    final byId = <String, Json>{
      if (localHistoryOwner != null)
        for (final Json row in _history(account, localHistoryOwner))
          row['id'] as String: row,
      for (final Json row in _history(account)) row['id'] as String: row,
    };
    final matches =
        [
          for (final (index, row) in byId.values.indexed)
            if (DateTime.tryParse(row['time']?.toString() ?? '')
                case final DateTime at)
              (at, index, row),
        ]..sort((a, b) {
          final order = a.$1.compareTo(b.$1);
          return order == 0 ? b.$2.compareTo(a.$2) : order;
        });
    final gamesByMode = {'single': 0, 'lan': 0, 'online': 0};
    final mmrHistory = <Json>[
      if (account['createdAt'] case final String at)
        {'mmr': _initialMmr, 'at': at},
    ];
    final recentMatches = <Json>[];
    var wins = 0, losses = 0, draws = 0, streak = 0, bestStreak = 0;
    var ratedGames = 0, totalPlayTime = 0, timedGames = 0;
    for (final (finishedAt, _, row) in matches) {
      final mode = _matchMode(row['mode']);
      if (mode == null) continue;
      final game = row['game'];
      if (game is! Map || game['players'] is! List) continue;
      final players = game['players'] as List;
      if (players.length < 2) continue;
      final room = mode == 'online' ? _rooms[row['id']] : null;
      final player =
          row['player'] as int? ??
          switch (mode) {
            'online' when room?['host'] == id => 0,
            'online' when room?['guest'] == id => 1,
            'single' => 0,
            'lan'
                when players
                        .where((name) => name == _displayName(account))
                        .length ==
                    1 =>
              players.indexOf(_displayName(account)),
            _ => null,
          };
      if (player == null || player < 0 || player >= players.length) continue;
      final result = row['result'] as String? ?? _archivedResult(game, player);
      switch (result) {
        case 'win':
          wins++;
          streak++;
          bestStreak = max(bestStreak, streak);
        case 'loss':
          losses++;
          streak = 0;
        case 'draw':
          draws++;
          streak = 0;
        default:
          continue;
      }
      gamesByMode[mode] = gamesByMode[mode]! + 1;
      final at = row['time'] as String;
      final rated = mode == 'online' && row['rated'] == true;
      if (rated) {
        ratedGames++;
        if (row['mmrAfter'] case final int rating) {
          mmrHistory.add({'mmr': rating, 'at': at});
        }
      }
      final startedAt = game['startedAt'];
      final endedAt = finishedAt.millisecondsSinceEpoch;
      final duration = startedAt is! int || startedAt < 0 || startedAt > endedAt
          ? null
          : (endedAt - startedAt) ~/ 1000;
      if (duration != null) {
        totalPlayTime += duration;
        timedGames++;
      }
      final opponentId =
          row['opponentId'] ?? room?[player == 0 ? 'guest' : 'host'];
      if (recentMatches.length == 5) recentMatches.removeAt(0);
      recentMatches.add({
        'id': row['id'],
        'opponent': players[player == 0 ? 1 : 0],
        'opponentId': opponentId ?? '',
        'opponentAvatar': _accounts[opponentId]?['avatar'] ?? '',
        'result': result,
        'mode': mode,
        'date': at,
        'mmrChange': rated ? row['delta'] : null,
        'boardSize': game['size'],
        'duration': duration,
      });
    }
    final gamesPlayed = wins + losses + draws;
    return {
      ..._public(account, place: place),
      'place': place,
      'email': account['email'],
      'allowInvites': account['allowInvites'],
      'bio': account['bio'] ?? '',
      'online': _online(id, DateTime.now()),
      'lastSeenAt':
          _lastActive[id]?.toUtc().toIso8601String() ?? account['lastSeenAt'],
      'createdAt': account['createdAt'],
      'updatedAt': account['updatedAt'],
      'nextRank': next?.$2 ?? '',
      'rankProgress': next == null
          ? 1.0
          : (mmr - _ranks[rank].$1) / (next.$1 - _ranks[rank].$1),
      'gamesPlayed': gamesPlayed,
      'wins': wins,
      'losses': losses,
      'draws': draws,
      'winRate': gamesPlayed == 0 ? 0.0 : wins * 100 / gamesPlayed,
      'currentStreak': streak,
      'bestStreak': bestStreak,
      'friendsCount': (account['friends'] as List).length,
      'gamesByMode': gamesByMode,
      'ratedGames': ratedGames,
      'unratedGames': gamesPlayed - ratedGames,
      'totalPlayTime': totalPlayTime,
      'averageGameDuration': timedGames == 0
          ? null
          : totalPlayTime / timedGames,
      'mmrHistory': mmrHistory,
      'recentMatches': recentMatches.reversed.toList(),
    };
  }

  Json _byLogin(String value) {
    for (final account in _accounts.values) {
      if (account['login'] == value || account['email'] == value)
        return account;
    }
    throw const ApiError('Неверный логин или пароль', 401);
  }

  String _text(Json data, String key, {int max = 120}) {
    final value = data[key];
    if (value is! String || value.length > max)
      throw const ApiError('Проверьте данные формы');
    return value.trim();
  }

  String _friendId(Json data) {
    final id = _text(data, 'id').toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(id)) {
      throw const ApiError('Введите ID из восьми букв или цифр');
    }
    return id;
  }

  String _friendStatus(Json account, Json other) {
    if (account['id'] == other['id']) return 'self';
    if ((account['friends'] as List).contains(other['id'])) return 'friends';
    if ((account['pending'] as List).contains(other['id'])) return 'incoming';
    if ((other['pending'] as List).contains(account['id'])) return 'sent';
    return 'available';
  }

  String _password(Json data) {
    final value = data['password'];
    if (value is! String || value.length < 8 || value.length > 128) {
      throw const ApiError('Пароль должен содержать от 8 до 128 символов');
    }
    return value;
  }

  (String, String) _registrationIdentity(Json data) {
    final login = _text(data, 'login', max: 24).toLowerCase();
    final email = _text(data, 'email').toLowerCase();
    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(login)) {
      throw const ApiError('Логин: 3–24 латинские буквы, цифры или _');
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      throw const ApiError('Укажите действующую почту');
    }
    return (login, email);
  }

  void _checkRegistrationAvailable(String login, String email) {
    if (_accounts.values.any(
      (a) => a['login'] == login || a['email'] == email,
    )) {
      throw const ApiError('Логин или почта уже используются', 409);
    }
  }

  Json _roomView(Json room, String me, {bool includeGame = false}) => {
    'id': room['id'],
    'host': room['host'],
    'name': room['name'],
    'size': room['size'],
    'turnSeconds': room['turnSeconds'] ?? 0,
    'rated': room['rated'],
    'treasures': room['treasures'] == true,
    'guest': room['guest'],
    'version': room['version'],
    'private': room['private'],
    if (includeGame) ...{
      'player': room['host'] == me ? 0 : 1,
      'game': _games[room['id']]?.toJson(),
      'delta': room['delta'],
      if (room['archiveId'] != null) 'archiveId': room['archiveId'],
      if (room['finishedAt'] != null) 'finishedAt': room['finishedAt'],
      'serverTime': DateTime.now().millisecondsSinceEpoch,
    },
  };

  bool _member(Json room, String me) =>
      room['host'] == me || room['guest'] == me;
  Json _room(Json input) =>
      _rooms[_text(input, 'room', max: 8).toUpperCase()] ??
      (throw const ApiError('Игра не найдена', 404));
  List _history(Json account, [String? localOwner]) {
    if (localOwner == null) return account['history'] as List;
    final scopes =
        account.putIfAbsent('deviceHistories', () => <String, List>{}) as Map;
    return scopes.putIfAbsent(localOwner, () => <Json>[]) as List;
  }

  // Reconcile the server deadline before returning game state or accepting a
  // move. No background loop advances unattended rooms.
  bool _expireRoomTurn(Json room) {
    final game = _games[room['id']];
    if (game == null || !game.expireTurn(DateTime.now())) return false;
    room['version'] = (room['version'] as int) + 1;
    if (game.finished) _recordRoom(room, game);
    return true;
  }

  void _recordRoom(Json room, Game game) {
    if (room['delta'] != null) return;
    final ids = [room['host'] as String, room['guest'] as String];
    final delta = <int>[0, 0];
    if (room['rated'] == true && game.winners.length == 1) {
      final winner = game.winners.single;
      delta[winner] = 25;
      delta[1 - winner] = -25;
    }
    room['delta'] = delta;
    final finishedAt = DateTime.now().toUtc().toIso8601String();
    room['finishedAt'] = finishedAt;
    final snapshot = game.toJson();
    for (var i = 0; i < ids.length; i++) {
      final account = _accounts[ids[i]]!;
      final previous = account['mmr'] as int;
      account['mmr'] = max(0, previous + delta[i]);
      delta[i] = (account['mmr'] as int) - previous;
      final history = _history(account);
      final archiveId = room['archiveId'] ?? room['id'];
      history.removeWhere((row) => row['id'] == archiveId);
      history.insert(0, {
        'id': archiveId,
        'time': finishedAt,
        'rated': room['rated'],
        'delta': delta[i],
        'mode': lanOnly ? 'Локальная сеть' : 'Интернет',
        'player': i,
        'opponentId': ids[1 - i],
        'result': _result(game, i),
        if (room['rated'] == true) 'mmrAfter': account['mmr'],
        'game': snapshot,
      });
    }
  }

  // The history scope is supplied only by the on-device app, never over HTTP.
  Future<Json> dispatch(
    String route,
    Json data,
    String? token, {
    String? localHistoryOwner,
  }) async {
    if (route == '/health') {
      if (token != null && token.length == 48) {
        final session = _sessions[_digest(token)];
        final now = DateTime.now();
        if (session != null && session.$2.isAfter(now)) {
          _lastActive[session.$1] = now;
          final account = _accounts[session.$1]!;
          final previous = DateTime.tryParse(
            account['lastSeenAt'] as String? ?? '',
          );
          if (previous == null || now.difference(previous).inMinutes >= 1) {
            account['lastSeenAt'] = now.toUtc().toIso8601String();
            await _save();
          }
        }
      }
      return {
        'status': 'ok',
        'service': 'DotWar',
        'protocol': 1,
        'lan': lanOnly,
        'turnClock': true,
      };
    }
    if (route == '/lan/session' && lanOnly) {
      final name = _text(data, 'name', max: 16);
      if (name.isEmpty) throw const ApiError('Укажите никнейм');
      final id = _id(_accounts);
      final a = _account(id, id.toLowerCase(), '', '', '', '')..['name'] = name;
      _accounts[id] = a;
      return _session(a);
    }
    if (!lanOnly) {
      if (route == '/register') {
        final (login, email) = _registrationIdentity(data);
        final password = _password(data);
        _checkRegistrationAvailable(login, email);
        final salt = _code(24), recovery = _code(24);
        final hash = await _derive(password, salt);
        _checkRegistrationAvailable(login, email);
        final id = _id(_accounts);
        final account = _account(
          id,
          login,
          email,
          salt,
          hash,
          _digest(recovery),
        );
        _accounts[id] = account;
        final credentials = _session(account)..['recovery'] = recovery;
        await _save();
        return credentials;
      }
      if (route == '/login') {
        final login = _text(data, 'login').toLowerCase();
        final password = _password(data);
        Json? account;
        try {
          account = _byLogin(login);
        } on ApiError {
          /* Same hash cost for unknown accounts. */
        }
        final hash = await _derive(
          password,
          account?['salt'] as String? ?? 'INVALIDACCOUNT',
        );
        if (account == null || !_same(hash, account['hash'] as String))
          throw const ApiError('Неверный логин или пароль', 401);
        final credentials = _session(account);
        await _save();
        return credentials;
      }
      if (route == '/recover') {
        final login = _text(data, 'login').toLowerCase();
        final code = _text(data, 'recovery', max: 24).toUpperCase();
        final password = _password(data);
        Json? account;
        try {
          account = _byLogin(login);
        } on ApiError {
          /* Uniform error. */
        }
        if (account == null ||
            !_same(_digest(code), account['recovery'] as String))
          throw const ApiError('Неверный логин или код восстановления', 401);
        final salt = _code(24), next = _code(24);
        final digest = await _derive(password, salt);
        account['salt'] = salt;
        account['hash'] = digest;
        account['recovery'] = _digest(next);
        _sessions.removeWhere((_, s) => s.$1 == account!['id']);
        final credentials = _session(account)..['recovery'] = next;
        await _save();
        return credentials;
      }
    }

    final account = _authenticated(token);
    final me = account['id'] as String;
    final now = DateTime.now();
    _lastActive[me] = now;
    if (lanOnly && !route.startsWith('/rooms/'))
      throw const ApiError('Маршрут недоступен', 404);
    switch (route) {
      case '/profile':
        return {'profile': _profile(account, localHistoryOwner)};
      case '/logout':
        _sessions.remove(_digest(token!));
        account['lastSeenAt'] = now.toUtc().toIso8601String();
        if (!_sessions.values.any(
          (entry) => entry.$1 == me && entry.$2.isAfter(now),
        )) {
          _lastActive.remove(me);
        }
        await _save();
        return {};
      case '/profile/save':
        final name = _text(
          data,
          data.containsKey('username') ? 'username' : 'name',
          max: 48,
        );
        if (name.isEmpty || name.runes.length > 16)
          throw const ApiError('Введите никнейм до 16 символов');
        final avatar = _text(data, 'avatar', max: 200000);
        if (avatar.isNotEmpty) {
          try {
            final bytes = base64Decode(avatar);
            if (bytes.length < 8 ||
                bytes[0] != 137 ||
                bytes[1] != 80 ||
                bytes[2] != 78 ||
                bytes[3] != 71)
              throw const FormatException();
          } on FormatException {
            throw const ApiError('Недопустимое изображение');
          }
        }
        account.addAll({
          'name': name,
          'avatar': avatar,
          'allowInvites': data['allowInvites'] == true,
          if (data.containsKey('bio')) 'bio': _text(data, 'bio', max: 240),
          'updatedAt': now.toUtc().toIso8601String(),
        });
        await _save();
        return {'profile': _profile(account, localHistoryOwner)};
      case '/rating':
        final ranked = _rating().take(100).toList();
        return {
          'players': [
            for (var i = 0; i < ranked.length; i++)
              _public(ranked[i], place: i + 1),
          ],
        };
      case '/history':
        final history = _history(account, localHistoryOwner);
        if (!data.containsKey('limit') && !data.containsKey('after')) {
          return {'history': history};
        }
        final limit = data['limit'] ?? 20;
        if (limit is! int || limit < 1 || limit > 100) {
          throw const ApiError('Размер страницы должен быть от 1 до 100');
        }
        var start = 0;
        if (data.containsKey('after')) {
          final after = _text(data, 'after', max: 30);
          start = history.indexWhere((row) => row['id'] == after) + 1;
          if (start == 0)
            throw const ApiError('Запись истории не найдена', 404);
        }
        final end = min(history.length, start + limit);
        final page = history.sublist(start, end);
        return {
          'history': page,
          'nextCursor': end < history.length ? page.last['id'] : null,
        };
      case '/history/local':
        final history = _history(account, localHistoryOwner);
        final mode = _text(data, 'mode', max: 40);
        final kind = _matchMode(mode);
        if (kind != 'single' && kind != 'lan' && mode != 'Демонстрация') {
          throw const ApiError('Недопустимый режим локальной партии');
        }
        final id = _text(data, 'id', max: 30);
        if (!history.any((item) => item['id'] == id)) {
          final snapshot = object(data['game']);
          final game = Game.fromJson(snapshot);
          if (!game.finished) throw const ApiError('Партия ещё не закончена');
          final player = kind == 'single' ? 0 : data['player'];
          if (player != null &&
              (player is! int || player < 0 || player >= game.players.length)) {
            throw const ApiError('Участник партии не найден');
          }
          final time = data['time'] == null
              ? null
              : DateTime.tryParse(_text(data, 'time', max: 40));
          history.insert(0, {
            'id': id,
            'time': (time ?? DateTime.now()).toUtc().toIso8601String(),
            'rated': false,
            'delta': 0,
            'mode': mode,
            if (player is int && kind != null) ...{
              'player': player,
              'result': _result(game, player),
            },
            'game': snapshot,
          });
          await _save();
        }
        return {};
      case '/friends':
        return {
          'friends': (account['friends'] as List)
              .map(
                (id) => {
                  ..._public(_accounts[id]!),
                  'online': _online(id as String, now),
                },
              )
              .toList(),
          'pending': (account['pending'] as List)
              .map((id) => _public(_accounts[id]!))
              .toList(),
          'invites': [
            for (final entry in account['invites'] as List)
              if (_rooms[entry['room']] case final Json room
                  when room['guest'] == null)
                {
                  ...entry as Map<String, dynamic>,
                  'treasures': room['treasures'] == true,
                  'turnSeconds': room['turnSeconds'] ?? 0,
                },
          ],
        };
      case '/friends/find':
        final other = _accounts[_friendId(data)];
        if (other == null) return {'status': 'not_found'};
        return {
          'player': _public(other),
          'status': _friendStatus(account, other),
        };
      case '/friends/request':
        final id = _friendId(data);
        final other = _accounts[id];
        if (other == null)
          throw const ApiError('Игрок с таким ID не найден', 404);
        final status = _friendStatus(account, other);
        if (status == 'self') {
          throw const ApiError('Нельзя отправить запрос самому себе');
        }
        if (status != 'available') return {'status': status};
        (other['pending'] as List).add(me);
        await _save();
        return {'status': 'sent'};
      case '/friends/answer':
        final id = _friendId(data);
        if (!(account['pending'] as List).remove(id))
          throw const ApiError('Запрос не найден', 404);
        final other = _accounts[id]!;
        if (data['accept'] == true) {
          final friends = account['friends'] as List;
          final otherFriends = other['friends'] as List;
          if (!friends.contains(id)) friends.add(id);
          if (!otherFriends.contains(me)) otherFriends.add(me);
          (other['pending'] as List).remove(me);
        }
        await _save();
        return {};
      case '/friends/invite/decline':
        final id = _text(data, 'room', max: 8);
        (account['invites'] as List).removeWhere(
          (record) => record['room'] == id,
        );
        await _save();
        return {};
      case '/rooms/list':
        final entries = _rooms.values
            .where(
              (r) =>
                  _member(r, me) && _games[r['id']]?.finished != true ||
                  r['guest'] == null && r['private'] == false,
            )
            .take(100);
        return {
          'rooms': entries.map((r) => _roomView(r, me)).toList(),
          'turnClock': true,
        };
      case '/rooms/create':
        final size = data['size'];
        if (size is! int || size < 4 || size > 20)
          throw const ApiError('Выберите поле 4–20');
        final turnSeconds = data['turnSeconds'] ?? 0;
        if (turnSeconds is! int || !Game.validTurnSeconds(turnSeconds))
          throw const ApiError('Выберите время хода от 5 до 120 секунд');
        final current = _rooms.values
            .where((r) => r['host'] == me && r['guest'] == null)
            .length;
        if (current >= 5)
          throw const ApiError('Закройте лишние ожидающие игры');
        final friend = data['friend'] as String?;
        final Json? other =
            friend != null && (account['friends'] as List).contains(friend)
            ? _accounts[friend]
            : null;
        if (friend != null && (other == null || other['allowInvites'] != true))
          throw const ApiError('Игрок не принимает приглашения');
        final id = _id(_rooms, 6);
        final name = (account['name'] as String).isEmpty
            ? account['login']
            : account['name'];
        final room = {
          'id': id,
          if (lanOnly) 'archiveId': 'LAN-${_code(24)}',
          'host': me,
          'name': name,
          'size': size,
          'turnSeconds': turnSeconds,
          'rated': !lanOnly && friend == null && data['rated'] == true,
          'treasures': data['treasures'] == true,
          'private': friend != null,
          'invited': friend,
          'guest': null,
          'version': 0,
          'created': DateTime.now().millisecondsSinceEpoch,
        };
        _rooms[id] = room;
        if (other != null)
          (other['invites'] as List).add({
            'room': id,
            'name': name,
            'from': me,
          });
        await _save();
        return _roomView(room, me, includeGame: true);
      case '/rooms/join':
        final room = _room(data);
        if (_member(room, me)) {
          if (_expireRoomTurn(room)) await _save();
          return _roomView(room, me, includeGame: true);
        }
        if (room['guest'] != null ||
            (room['private'] == true && room['invited'] != me))
          throw const ApiError('К этой игре нельзя присоединиться', 409);
        room['guest'] = me;
        room['version'] = 1;
        final host = _accounts[room['host']]!;
        final size = room['size'] as int;
        final players = [_displayName(host), _displayName(account)];
        final active = _secure.nextInt(2);
        final turnSeconds = room['turnSeconds'] as int? ?? 0;
        _games[room['id'] as String] = room['treasures'] == true
            ? Game.withTreasures(
                size,
                players,
                active: active,
                random: _secure,
                turnSeconds: turnSeconds,
              )
            : Game(size, players, active: active, turnSeconds: turnSeconds);
        (account['invites'] as List).removeWhere(
          (v) => v['room'] == room['id'],
        );
        await _save();
        return _roomView(room, me, includeGame: true);
      case '/rooms/state':
        final room = _room(data);
        if (!_member(room, me))
          throw const ApiError('Игра доступна только участникам', 403);
        if (_expireRoomTurn(room)) {
          await _save();
          return _roomView(room, me, includeGame: true);
        }
        if (data['version'] == room['version']) return {'unchanged': true};
        return _roomView(room, me, includeGame: true);
      case '/rooms/cancel':
        final room = _room(data);
        if (room['host'] != me || room['guest'] != null)
          throw const ApiError('Эту игру уже нельзя закрыть');
        _rooms.remove(room['id']);
        await _save();
        return {};
      case '/rooms/move':
        final room = _room(data);
        if (!_member(room, me))
          throw const ApiError('Игра доступна только участникам', 403);
        if (_expireRoomTurn(room)) {
          await _save();
          return _roomView(room, me, includeGame: true);
        }
        if (data['version'] != room['version'])
          throw const ApiError('Позиция обновилась. Повторите действие', 409);
        final game =
            _games[room['id']] ?? (throw const ApiError('Дождитесь соперника'));
        final seat = room['host'] == me ? 0 : 1;
        final action = _text(data, 'action', max: 16);
        if (game.active != seat &&
            !{'end', 'accept', 'decline'}.contains(action))
          throw const ApiError('Сейчас ход соперника', 409);
        switch (action) {
          case 'tap':
            final vertex = data['vertex'];
            if (vertex is! int) throw const ApiError('Выберите пересечение');
            game.tap(vertex);
          case 'pass':
            game.pass();
          case 'cancel':
            game.cancel();
          case 'end':
            game.proposeEnd(seat);
          case 'accept':
            game.answerEnd(seat, true);
          case 'decline':
            game.answerEnd(seat, false);
          default:
            throw const ApiError('Неизвестное действие');
        }
        room['version'] = (room['version'] as int) + 1;
        if (game.finished) _recordRoom(room, game);
        await _save();
        return _roomView(room, me, includeGame: true);
      default:
        throw const ApiError('Маршрут не найден', 404);
    }
  }

  Future<void> listen(InternetAddress address, int port) async {
    _http = await HttpServer.bind(address, port);
    _http!.listen((request) => unawaited(_handle(request)));
  }

  Future<void> close() async {
    await _http?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers.contentType = ContentType.json;
    response.headers.set('cache-control', 'no-store');
    final route = request.uri.path;
    try {
      final auth = request.headers.value('authorization');
      final token = auth != null && auth.startsWith('Bearer ')
          ? auth.substring(7)
          : null;
      if (route == '/health' && request.method == 'GET') {
        response.write(jsonEncode(await dispatch(route, {}, token)));
        return;
      }
      if (request.method != 'POST')
        throw const ApiError('Используйте POST', 405);
      if ({'/login', '/register', '/recover', '/lan/session'}.contains(route)) {
        final address = request.connectionInfo?.remoteAddress;
        final forwarded = address?.isLoopback == true
            ? request.headers.value('x-real-ip')
            : null;
        final key = forwarded ?? address?.address ?? 'local';
        final now = DateTime.now();
        final attempts = _rate.putIfAbsent(key, () => []);
        attempts.removeWhere(
          (time) => now.difference(time) > const Duration(minutes: 1),
        );
        if (attempts.length >= 12)
          throw const ApiError(
            'Слишком много попыток. Повторите через минуту',
            429,
          );
        attempts.add(now);
        if (_rate.length > 1024)
          _rate.removeWhere(
            (_, values) =>
                now.difference(values.last) > const Duration(minutes: 1),
          );
      }
      final body = BytesBuilder(copy: false);
      await for (final chunk in request.timeout(const Duration(seconds: 10))) {
        body.add(chunk);
        if (body.length > 700000)
          throw const ApiError('Запрос слишком большой', 413);
      }
      final data = object(jsonDecode(utf8.decode(body.takeBytes())));
      response.write(jsonEncode(await dispatch(route, data, token)));
    } on ApiError catch (e) {
      response.statusCode = e.status;
      response.write(jsonEncode({'error': e.message}));
    } on GameRule catch (e) {
      response.statusCode = 400;
      response.write(jsonEncode({'error': e.message}));
    } on FormatException {
      response.statusCode = 400;
      response.write('{"error":"Некорректный формат запроса"}');
    } on TimeoutException {
      response.statusCode = 408;
      response.write('{"error":"Время ожидания истекло"}');
    } on TypeError {
      response.statusCode = 400;
      response.write('{"error":"Некорректные параметры запроса"}');
    } catch (error, stack) {
      stderr.writeln('$error\n$stack');
      response.statusCode = 500;
      response.write('{"error":"Ошибка сервера"}');
    } finally {
      await response.close();
    }
  }
}
