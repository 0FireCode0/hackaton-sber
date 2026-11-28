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

const _ranks = [
  (0, 'Рекрут'),
  (201, 'Рыцарь'),
  (401, 'Легенда'),
  (601, 'Властелин'),
  (801, 'Титан'),
];
const _onlineWindow = Duration(seconds: 30);

int _rankIndex(int mmr) {
  var i = _ranks.length - 1;
  while (i > 0 && mmr < _ranks[i].$1) {
    i--;
  }
  return i;
}

String rankOf(int mmr) => _ranks[_rankIndex(mmr)].$2;

typedef _ProfileMatch = ({
  Map entry,
  List players,
  DateTime date,
  String mode,
  int? player,
  String? result,
  String? opponentId,
});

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
    for (final entry in object(data['lastActive'] ?? {}).entries) {
      if (_accounts.containsKey(entry.key) && entry.value is int) {
        _lastActive[entry.key] = DateTime.fromMillisecondsSinceEpoch(
          entry.value as int,
          isUtc: true,
        );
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
      'lastActive': _lastActive.map(
        (id, time) => MapEntry(id, time.millisecondsSinceEpoch),
      ),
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
  ) {
    final createdAt = DateTime.now().toUtc().toIso8601String();
    return {
      'id': id,
      'login': login,
      'email': email,
      'salt': salt,
      'hash': hash,
      'recovery': recovery,
      'name': '',
      'avatar': '',
      'bio': '',
      'createdAt': createdAt,
      'updatedAt': createdAt,
      'allowInvites': true,
      'mmr': 100,
      'mmrHistory': <Json>[
        {'mmr': 100, 'at': createdAt},
      ],
      'friends': <String>[],
      'pending': <String>[],
      'invites': <Json>[],
      'history': <Json>[],
    };
  }

  Json _session(Json account) {
    final token = _code(48);
    final now = DateTime.now();
    final id = account['id'] as String;
    _sessions.removeWhere((_, session) => !session.$2.isAfter(now));
    _sessions[_digest(token)] = (id, now.add(const Duration(days: 30)));
    _lastActive[id] = now;
    return {'token': token, 'profile': _profile(account, now)};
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

  String? _touchSession(String? token, DateTime now) {
    if (token == null || token.length != 48) return null;
    final session = _sessions[_digest(token)];
    if (session == null || !session.$2.isAfter(now)) return null;
    final id = session.$1;
    _lastActive[id] = now;
    return id;
  }

  int _compareRating(Json a, Json b) {
    final order = (b['mmr'] as int).compareTo(a['mmr'] as int);
    return order == 0
        ? (a['id'] as String).compareTo(b['id'] as String)
        : order;
  }

  List<Json> _rating() =>
      _accounts.values.where((a) => a['name'] != '').toList()
        ..sort(_compareRating);

  int? _place(Json account) {
    if (account['name'] == '') return null;
    var place = 1;
    for (final other in _accounts.values) {
      if (other['name'] != '' && _compareRating(other, account) < 0) place++;
    }
    return place;
  }

  Json _public(Json account, {int? place}) {
    final mmr = account['mmr'] as int;
    if (mmr > 800) place ??= _place(account);
    return {
      'id': account['id'],
      'login': account['login'],
      'name': account['name'],
      'avatar': account['avatar'],
      'mmr': mmr,
      'rank': rankOf(mmr),
      if (place != null) 'place': place,
    };
  }

  Json _profile(Json account, DateTime now) {
    final mmr = account['mmr'] as int;
    final rank = _rankIndex(mmr);
    final next = rank + 1 < _ranks.length ? _ranks[rank + 1] : null;
    final minimum = _ranks[rank].$1;
    final place = account['hash'] == '' ? null : _place(account);
    final lastSeen = _lastActive[account['id']];
    return {
      ..._public(account, place: place),
      'username': account['name'],
      'bio': account['bio'] ?? '',
      'email': account['email'],
      'allowInvites': account['allowInvites'],
      'online': lastSeen?.isAfter(now.subtract(_onlineWindow)) ?? false,
      'lastSeenAt': lastSeen?.toUtc().toIso8601String(),
      'createdAt': account['createdAt'],
      'updatedAt': account['updatedAt'],
      'place': place,
      'nextRank': next?.$2,
      'rankProgress': next == null ? 1.0 : (mmr - minimum) / (next.$1 - minimum),
      'friendsCount': (account['friends'] as List).length,
      'mmrHistory': account['mmrHistory'] ?? const [],
      ..._matchStats(account),
    };
  }

  String? _matchMode(Object? mode) => switch (mode) {
    'На одном устройстве' || 'Игра с ботом' => 'single',
    'Локальная сеть' => 'lan',
    'Интернет' => 'online',
    _ => null,
  };

  int? _namedSeat(List players, Json account) {
    for (final name in [account['name'], account['login']]) {
      final seat = players.indexOf(name);
      if (seat >= 0 && seat == players.lastIndexOf(name)) return seat;
    }
    return null;
  }

  String? _savedResult(Map game, int? player, int seats) {
    if (player == null || game['territories'] is! List) return null;
    final scores = List<int>.filled(seats, 0);
    for (final territory in game['territories'] as List) {
      if (territory is! Map ||
          territory['player'] is! int ||
          territory['area2'] is! int) {
        return null;
      }
      final seat = territory['player'] as int;
      final area = territory['area2'] as int;
      if (seat < 0 || seat >= seats || area < 0) return null;
      scores[seat] += area;
    }
    final own = scores[player];
    var tied = false;
    for (var i = 0; i < scores.length; i++) {
      if (i == player) continue;
      if (scores[i] > own) return 'loss';
      if (scores[i] == own) tied = true;
    }
    return tied ? 'draw' : 'win';
  }

  _ProfileMatch? _profileMatch(Object? raw, Json account) {
    if (raw is! Map ||
        raw['id'] is! String ||
        raw['time'] is! String ||
        raw['game'] is! Map) {
      return null;
    }
    final mode = _matchMode(raw['mode']); // Demos have no human participant.
    final date = DateTime.tryParse(raw['time'] as String);
    final game = raw['game'] as Map;
    final players = game['players'];
    if (mode == null ||
        date == null ||
        game['finished'] != true ||
        players is! List ||
        players.length < 2 ||
        players.length > 3) {
      return null;
    }
    int? player;
    var opponentId = raw['opponentId'] is String
        ? raw['opponentId'] as String
        : null;
    if (raw['player'] case final int seat
        when seat >= 0 && seat < players.length) {
      player = seat;
    } else if (mode == 'online') {
      // Legacy official entries identify the seat in the persisted room.
      // Local uploads on older servers could set mode but never set rated.
      final room = _rooms[raw['id']];
      final id = account['id'];
      if (room != null && room['host'] == id) {
        player = 0;
        opponentId = room['guest'] as String?;
      } else if (room != null && room['guest'] == id) {
        player = 1;
        opponentId = room['host'] as String?;
      } else if (raw['rated'] == true) {
        player = _namedSeat(players, account);
      } else {
        return null;
      }
    } else {
      player = mode == 'single' ? 0 : _namedSeat(players, account);
    }
    return (
      entry: raw,
      players: players,
      date: date,
      mode: mode,
      player: player,
      result:
          raw['result'] as String? ?? _savedResult(game, player, players.length),
      opponentId: opponentId,
    );
  }

  Json _recentMatch(_ProfileMatch match) {
    final player = match.player;
    final entry = match.entry;
    return {
      'id': entry['id'],
      'opponent': player == null
          ? null
          : [
              for (var i = 0; i < match.players.length; i++)
                if (i != player) match.players[i],
            ].join(' · '),
      'opponentId': match.opponentId,
      'opponentAvatar': match.mode == 'online'
          ? (_accounts[match.opponentId]?['avatar'] ?? '')
          : '',
      'result': match.result,
      'mode': match.mode,
      'date': entry['time'],
      'mmrChange': entry['rated'] == true ? entry['delta'] : null,
      'boardSize': (entry['game'] as Map)['size'],
      'duration': entry['duration'],
    };
  }

  Json _matchStats(Json account) {
    final matches = <_ProfileMatch>[
      for (final entry in _history(account))
        if (_profileMatch(entry, account) case final match?) match,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final counts = {'single': 0, 'lan': 0, 'online': 0};
    var wins = 0, losses = 0, draws = 0, streak = 0, best = 0;
    for (final match in matches) {
      counts[match.mode] = counts[match.mode]! + 1;
      switch (match.result) {
        case 'win':
          wins++;
          streak++;
          best = max(best, streak);
        case 'loss':
          losses++;
          streak = 0;
        case 'draw':
          draws++;
          streak = 0;
        default:
          // An unknown legacy result cannot prove two wins were consecutive.
          streak = 0;
      }
    }
    return {
      'gamesPlayed': matches.length,
      'wins': wins,
      'losses': losses,
      'draws': draws,
      'winRate': matches.isEmpty ? 0.0 : wins * 100 / matches.length,
      'currentStreak': streak,
      'bestStreak': best,
      'gamesByMode': counts,
      'recentMatches': [
        for (var i = matches.length - 1; i >= max(0, matches.length - 5); i--)
          _recentMatch(matches[i]),
      ],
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
      throw const ApiError('Укажите корректный адрес почты');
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
      if (room['finishedAt'] != null) 'duration': room['duration'],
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
    final scopes = account.putIfAbsent(
      'deviceHistories',
      () => <String, List>{},
    ) as Map;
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
    final rated = room['rated'] == true;
    final winners = game.winners;
    if (rated && winners.length == 1) {
      final winner = winners.single;
      delta[winner] = 25;
      delta[1 - winner] = -25;
    }
    room['delta'] = delta;
    final finished = DateTime.now().toUtc();
    final finishedAt = finished.toIso8601String();
    final started = room['startedAt'] as int?;
    final duration = started == null
        ? null
        : max(0, (finished.millisecondsSinceEpoch - started) ~/ 1000);
    room['finishedAt'] = finishedAt;
    room['duration'] = duration;
    final snapshot = game.toJson();
    for (var i = 0; i < ids.length; i++) {
      final account = _accounts[ids[i]]!;
      final previous = account['mmr'] as int;
      account['mmr'] = max(0, previous + delta[i]);
      delta[i] = (account['mmr'] as int) - previous;
      if (rated) {
        final points = account.putIfAbsent('mmrHistory', () => <Json>[]) as List;
        points.add({'mmr': account['mmr'], 'at': finishedAt});
      }
      final history = _history(account);
      final id = room['archiveId'] ?? room['id'];
      history.removeWhere((entry) => entry['id'] == id);
      history.insert(0, {
        'id': id,
        'time': finishedAt,
        'rated': rated,
        'delta': delta[i],
        'mode': lanOnly ? 'Локальная сеть' : 'Интернет',
        'player': i,
        'opponentId': ids[1 - i],
        'result': !winners.contains(i)
            ? 'loss'
            : winners.length == 1
            ? 'win'
            : 'draw',
        'duration': duration,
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
      _touchSession(token, DateTime.now());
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

    final now = DateTime.now();
    final me = _touchSession(token, now);
    if (me == null) throw const ApiError('Войдите в аккаунт', 401);
    final account = _accounts[me]!;
    if (lanOnly && !route.startsWith('/rooms/'))
      throw const ApiError('Маршрут недоступен', 404);
    switch (route) {
      case '/profile':
        return {'profile': _profile(account, now)};
      case '/logout':
        _sessions.remove(_digest(token!));
        await _save();
        return {};
      case '/profile/save':
        final name = _text(data, 'name', max: 48);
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
        final bio = data.containsKey('bio') ? _text(data, 'bio', max: 320) : null;
        if (bio != null && bio.runes.length > 160) {
          throw const ApiError('Описание должно содержать до 160 символов');
        }
        account.addAll({
          'name': name,
          'avatar': avatar,
          if (bio != null) 'bio': bio,
          'allowInvites': data['allowInvites'] == true,
          'updatedAt': now.toUtc().toIso8601String(),
        });
        await _save();
        return {'profile': _profile(account, now)};
      case '/rating':
        final ranked = _rating().take(100).toList();
        return {
          'players': [
            for (var i = 0; i < ranked.length; i++)
              _public(ranked[i], place: i + 1),
          ],
        };
      case '/history':
        return {'history': _history(account, localHistoryOwner)};
      case '/history/local':
        final game = object(data['game']);
        if (game['finished'] != true)
          throw const ApiError('Партия ещё не закончена');
        final history = _history(account, localHistoryOwner);
        final mode = _text(data, 'mode', max: 40);
        final matchMode = _matchMode(mode);
        if (matchMode == 'online' || matchMode == null && mode != 'Демонстрация') {
          throw const ApiError('Недопустимый режим для локального архива');
        }
        final id = _text(data, 'id', max: 30);
        if (!history.any((item) => item['id'] == id)) {
          final time = data['time'] == null
              ? null
              : DateTime.tryParse(_text(data, 'time', max: 40));
          final players = game['players'];
          final player = data['player'];
          final duration = data['duration'];
          if (player != null &&
              (player is! int ||
                  players is! List ||
                  players.length < 2 ||
                  players.length > 3 ||
                  player < 0 ||
                  player >= players.length)) {
            throw const ApiError('Неизвестный участник партии');
          }
          if (duration != null && (duration is! int || duration < 0)) {
            throw const ApiError('Некорректная продолжительность партии');
          }
          final result = player is int && players is List
              ? _savedResult(game, player, players.length)
              : null;
          history.insert(0, {
            'id': id,
            'time': (time ?? DateTime.now()).toUtc().toIso8601String(),
            'rated': false,
            'delta': 0,
            'mode': mode,
            if (player != null) 'player': player,
            if (result != null) 'result': result,
            if (duration != null) 'duration': duration,
            if (matchMode == 'lan' && data['opponentId'] != null)
              'opponentId': _text(data, 'opponentId', max: 40),
            'game': game,
          });
          await _save();
        }
        return {};
      case '/friends':
        final onlineSince = now.subtract(_onlineWindow);
        return {
          'friends': (account['friends'] as List)
              .map(
                (id) => {
                  ..._public(_accounts[id]!),
                  'online': _lastActive[id]?.isAfter(onlineSince) ?? false,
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
        room['startedAt'] = now.millisecondsSinceEpoch;
        room['version'] = 1;
        final host = _accounts[room['host']]!;
        String display(Json a) => (a['name'] as String).isEmpty
            ? a['login'] as String
            : a['name'] as String;
        final size = room['size'] as int;
        final players = [display(host), display(account)];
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
      if ({
        '/login',
        '/register',
        '/recover',
        '/lan/session',
      }.contains(route)) {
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
