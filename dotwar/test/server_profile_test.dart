import 'dart:convert';
import 'dart:io';

import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profile combines authoritative and synced matches and survives reload', () async {
    final directory = await Directory.systemTemp.createTemp('dotwar-profile-');
    addTearDown(() => directory.delete(recursive: true));
    final state = File('${directory.path}/state.json');
    final server = DotWarServer(file: state);
    final credentials = [
      for (final login in ['first', 'second'])
        await server.dispatch('/register', {
          'login': login,
          'email': '$login@example.test',
          'password': 'test-account-password',
        }, null),
    ];
    final tokens = [for (final item in credentials) item['token'] as String];
    final ids = [for (final item in credentials) object(item['profile'])['id']];
    Future<Json> call(int seat, String route, [Json data = const {}]) =>
        server.dispatch(route, data, tokens[seat]);
    Future<Json> profile(DotWarServer source, int seat) async =>
        object((await source.dispatch('/profile', {}, tokens[seat]))['profile']);

    final initial = object(credentials.first['profile']);
    expect(initial['gamesPlayed'], 0);
    expect(initial['winRate'], 0);
    expect(initial['place'], isNull);
    expect(DateTime.parse(initial['createdAt'] as String).isUtc, isTrue);
    expect(initial['online'], isTrue);
    expect(DateTime.parse(initial['lastSeenAt'] as String).isUtc, isTrue);

    const avatar = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    final bio = '🌍' * 160;
    await call(0, '/profile/save', {
      'name': 'Хозяин', 'avatar': '', 'bio': bio, 'allowInvites': true,
    });
    await call(0, '/profile/save', {
      'name': 'Хозяин', 'avatar': '', 'allowInvites': true,
    });
    await call(1, '/profile/save', {
      'name': 'Соперник', 'avatar': avatar, 'allowInvites': true,
    });
    await call(0, '/friends/request', {'id': ids[1]});
    expect((await profile(server, 0))['friendsCount'], 0);
    await call(1, '/friends/answer', {'id': ids[0], 'accept': true});

    Future<Json> finish({required bool capture}) async {
      final created = await call(0, '/rooms/create', {'size': 4, 'rated': true});
      final id = created['id'];
      var room = await call(1, '/rooms/join', {'room': id});
      Future<void> move(int seat, String action, [int? vertex]) async {
        room = await call(seat, '/rooms/move', {
          'room': id,
          'version': room['version'],
          'action': action,
          'vertex': vertex,
        });
      }
      if (capture) {
        if (object(room['game'])['active'] == 1) {
          await move(1, 'tap', 24);
          await move(1, 'pass');
        }
        for (var i = 0; i < 2; i++) {
          await move(0, 'tap', i);
          await move(0, 'pass');
          await move(1, 'tap', 23 - i);
          await move(1, 'pass');
        }
        for (final vertex in [5, 0, 1, 5]) {
          await move(0, 'tap', vertex);
        }
      }
      await move(0, 'end');
      await move(1, 'accept');
      return room;
    }

    final won = await finish(capture: true);
    final drawn = await finish(capture: false);
    expect(won['duration'], isNonNegative);
    expect(drawn['delta'], [0, 0]);

    Game board(String first, String second, int winner) => Game(4, [first, second])
      ..territories.add(Territory(winner, [0, 1, 5], 1))
      ..finishDemo();
    Future<void> upload(
      String id, String mode, int day, Game game, {
      int? player, int? duration, String? opponentId,
    }) async {
      await call(0, '/history/local', {
        'id': id,
        'mode': mode,
        'time': DateTime.utc(2025, 1, day).toIso8601String(),
        'game': game.toJson(),
        'player': player,
        'duration': duration,
        'opponentId': opponentId,
        'result': 'win',
        'mmr': 9000,
        'delta': 9000,
        'rated': true,
      });
    }

    // Deliberately sync in a different order than the matches ended.
    final lan = board('Гость LAN', 'Старый ник', 1);
    await upload('LAN-recent', 'Локальная сеть', 5, lan,
        player: 1, duration: 73, opponentId: ids[1] as String);
    await upload('LAN-recent', 'Локальная сеть', 5, lan, player: 1);
    await upload('single-loss', 'Игра с ботом', 3, board('Хозяин', 'Бот', 1));
    await upload('single-first', 'На одном устройстве', 2, board('Хозяин', 'Друг', 0));
    await upload('single-late', 'Игра с ботом', 4, board('Хозяин', 'Бот', 0));
    await upload('demo', 'Демонстрация', 7, board('Бот 1', 'Бот 2', 0));
    await upload('LAN-legacy', 'Локальная сеть', 1, lan);
    await expectLater(
      upload('spoof', 'Интернет', 8, lan, player: 1),
      throwsA(isA<ApiError>()),
    );

    final restored = DotWarServer(file: state);
    await restored.load();
    final player = await profile(restored, 0);
    expect(player['username'], 'Хозяин');
    expect(player['bio'], bio);
    expect(player['createdAt'], initial['createdAt']);
    expect(DateTime.parse(player['updatedAt'] as String).isUtc, isTrue);
    expect(player['rank'], 'Рекрут');
    expect(player['nextRank'], 'Рыцарь');
    expect(player['rankProgress'], closeTo(125 / 201, 1e-10));
    expect(player['place'], 1);
    expect(player['mmr'], 125);
    expect(player['friendsCount'], 1);
    expect(player['gamesByMode'], {'single': 3, 'lan': 2, 'online': 2});
    expect(player['gamesPlayed'], 7);
    expect(player['wins'], 4);
    expect(player['losses'], 1);
    expect(player['draws'], 1);
    expect(player['winRate'], closeTo(400 / 7, 1e-10));
    expect(player['currentStreak'], 0);
    expect(player['bestStreak'], 3);
    final points = (player['mmrHistory'] as List).map(object).toList();
    expect(points.map((point) => point['mmr']), [100, 125, 125]);
    expect(points.map((point) => point['at']), [
      initial['createdAt'], won['finishedAt'], drawn['finishedAt'],
    ]);
    final recent = (player['recentMatches'] as List).map(object).toList();
    expect(recent.map((entry) => entry['id']), [
      drawn['id'], won['id'], 'LAN-recent', 'single-late', 'single-loss',
    ]);
    expect(recent.first['mmrChange'], 0);
    expect(recent[1], {
      'id': won['id'], 'opponent': 'Соперник', 'opponentId': ids[1],
      'opponentAvatar': avatar, 'result': 'win', 'mode': 'online',
      'date': won['finishedAt'], 'mmrChange': 25, 'boardSize': 4,
      'duration': won['duration'],
    });
    expect(recent[2]['opponent'], 'Гость LAN');
    expect(recent[2]['opponentAvatar'], '');
    expect(recent[2]['duration'], 73);
    expect(recent[2]['mmrChange'], isNull);
    expect(recent.last['result'], 'loss');
    final other = await profile(restored, 1);
    expect(other['mmr'], 75);
    expect(other['place'], 2);
    expect(other['losses'], 1);
    expect(other['gamesPlayed'], 2);

    final olderState = object(jsonDecode(await state.readAsString()));
    final olderAccount = (olderState['accounts'] as Map)[ids[0]] as Map;
    olderAccount.remove('createdAt');
    olderAccount.remove('updatedAt');
    olderAccount.remove('mmrHistory');
    final olderMatch = (olderAccount['history'] as List).singleWhere(
      (entry) => entry['id'] == won['id'],
    ) as Map;
    for (final key in ['player', 'opponentId', 'result', 'duration']) {
      olderMatch.remove(key);
    }
    await state.writeAsString(jsonEncode(olderState));
    final upgraded = DotWarServer(file: state);
    await upgraded.load();
    final upgradedProfile = await profile(upgraded, 0);
    expect(upgradedProfile['createdAt'], isNull);
    expect(upgradedProfile['mmrHistory'], isEmpty);
    expect(upgradedProfile['wins'], 4);
    final recovered = (upgradedProfile['recentMatches'] as List)[1] as Map;
    expect(recovered['opponentId'], ids[1]);
    expect(recovered['result'], 'win');
    expect(recovered['duration'], isNull);
  });
}
