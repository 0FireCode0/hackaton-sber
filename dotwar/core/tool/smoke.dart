import 'dart:io';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';

void check(bool accepted, String step) {
  if (!accepted) throw StateError(step);
}

Future<void> main() async {
  final then = Game(4, ['Ход 1', 'Ход 2', 'Ход 3']);
  then.tap(0);
  then.cancel();
  check(then.colors[0] == 0 && then.active == 0, 'reverted local move');
  then.tap(0);
  then.tap(0);
  then.tap(24);
  then.pass();
  then.tap(23);
  then.pass();
  check(then.active == 0, 'turn rotation for three players');

  final directory = await Directory.systemTemp.createTemp('dotwar-smoke-');
  final state = File('${directory.path}/storage.json');
  final server = DotWarServer(file: state);
  await server.listen(InternetAddress.loopbackIPv4, 0);
  final uri = Uri.parse('http://127.0.0.1:${server.port}');
  final clients = [DotWarClient.network(uri), DotWarClient.network(uri)];
  final ids = <String>[];
  try {
    check(
      (await clients.first.call('/health'))['service'] == 'DotWar',
      'HTTP health endpoint',
    );
    for (final (i, client) in clients.indexed) {
      final auth = await client.call('/register', {
        'login': 'player$i',
        'email': 'player$i@example.test',
        'password': 'temporary-password-$i',
      });
      client.token = auth['token'] as String;
      ids.add(object(auth['profile'])['id'] as String);
      await client.call('/profile/save', {
        'name': 'Игрок ${i + 1}',
        'avatar': '',
        'allowInvites': true,
      });
    }
    await clients[0].call('/friends/request', {'id': ids[1]});
    await clients[1].call('/friends/answer', {'id': ids[0], 'accept': true});
    final friendly = await clients[0].call('/rooms/create', {
      'size': 4,
      'friend': ids[1],
      'rated': true,
    });
    check(
      friendly['rated'] == false && friendly['private'] == true,
      'friendly match is always unrated',
    );
    check(
      ((await clients[1].call('/friends'))['invites'] as List).length == 1,
      'friend receives invite',
    );
    await clients[1].call('/friends/invite/decline', {'room': friendly['id']});

    final created = await clients[0].call('/rooms/create', {
      'size': 4,
      'rated': true,
    });
    final id = created['id'] as String;
    check(
      ((await clients[1].call('/rooms/list'))['rooms'] as List).any(
        (r) => r['id'] == id,
      ),
      'public game is listed',
    );
    var room = await clients[1].call('/rooms/join', {'room': id});
    final first = object(room['game'])['active'] as int;
    Future<void> move(int seat, String action, [int? at]) async {
      room = await clients[seat].call('/rooms/move', {
        'room': id,
        'version': room['version'],
        'action': action,
        'vertex': at,
      });
    }

    for (var i = 0; i < 2; i++) {
      await move(first, 'tap', i);
      await move(first, 'pass');
      await move(1 - first, 'tap', 24 - i);
      await move(1 - first, 'pass');
    }
    await move(first, 'tap', 5);
    await move(first, 'tap', 0);
    await move(first, 'tap', 1);
    await move(first, 'tap', 5);
    final capture = Game.fromJson(object(room['game']));
    check(
      capture.territories.length == 1 &&
          capture.scores2[first] == 1 &&
          capture.active == first,
      'native C++ capture and extra turn',
    );
    await move(first, 'end');
    await move(1 - first, 'decline');
    check(object(room['game'])['finished'] == false, 'opponent can decline');
    await move(first, 'end');
    await move(1 - first, 'accept');
    check(
      (room['delta'] as List)[first] == 25 &&
          (room['delta'] as List)[1 - first] == -25,
      'online rating adjustment',
    );
    final historyEntry =
        ((await clients[first].call('/history'))['history'] as List).single;
    check(
      historyEntry['rated'] == true &&
          (object(historyEntry['game'])['moves'] as List).length == 5,
      'rated history and per-move report',
    );
    final restarted = DotWarServer(file: state);
    await restarted.load();
    final persisted = await restarted.dispatch(
      '/profile',
      {},
      clients[first].token,
    );
    check(
      object(persisted['profile'])['mmr'] == 125,
      'ratings and sessions persist across restarts',
    );
  } finally {
    for (final client in clients) {
      client.close();
    }
    await server.close();
    await directory.delete(recursive: true);
  }

  final lan = DotWarServer(lanOnly: true);
  final host = DotWarClient.local(lan), guest = DotWarClient.local(lan);
  host.token =
      (await host.call('/lan/session', {'name': 'Хост'}))['token'] as String;
  guest.token =
      (await guest.call('/lan/session', {'name': 'Гость'}))['token'] as String;
  final room = await host.call('/rooms/create', {'size': 4, 'rated': true});
  final started = await guest.call('/rooms/join', {'room': room['id']});
  check(
    started['rated'] == false && started['game'] != null,
    'LAN game uses guest identities and no rating',
  );
  host.close();
  guest.close();
  stdout.writeln(
    'OK: local turns, native wall capture, online game, end consent, MMR, friends, invitations, history, persistence and LAN guest play.',
  );
}
