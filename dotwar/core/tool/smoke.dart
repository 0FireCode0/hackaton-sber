import 'dart:io';
import 'dart:math';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';

void check(bool accepted, String step) {
  if (!accepted) throw StateError(step);
}

void exerciseTurnRules() {
  final game = Game(4, ['Игрок', 'Бот']);
  game.tap(0);
  game.tap(1);
  game.tap(2);
  check(
    game.placed == 2 && game.colors.where((c) => c == 1).length == 1,
    'moving the draft never adds a second point',
  );
  game.pass();
  check(
    game.active == 1 && game.moves.single['vertex'] == 2,
    'confirming locks the last draft',
  );

  final human = Game(4, ['Игрок', 'Бот']);
  human.colors[0] = human.colors[1] = 1;
  human.tap(5);
  human.pass();
  check(
    human.territories.length == 1 &&
        human.scores2[0] == 1 &&
        human.active == 0 &&
        human.bonusTurn &&
        human.path.isEmpty,
    'auto closure shows, scores and grants a human bonus',
  );
  human.pass();
  check(
    human.active == 1 && !human.bonusTurn,
    'human can pass a bonus without placing',
  );

  final chain = Game(4, ['Первый', 'Второй']);
  for (final point in [0, 1, 13, 14]) {
    chain.colors[point] = 1;
  }
  chain.tap(5);
  chain.pass();
  check(chain.active == 0 && chain.bonusTurn, 'first capture gives one bonus');
  final restored = Game.fromJson(chain.toJson());
  restored.tap(19);
  restored.pass();
  check(
    restored.territories.length == 2 &&
        restored.scores2[0] == 2 &&
        restored.moves.length == 2 &&
        restored.active == 1 &&
        !restored.bonusTurn,
    'capture during a saved bonus scores and passes the turn',
  );
  check(rankOf(100) == 'Рекрут' && rankOf(201) == 'Рыцарь', 'rank names');

  final manual = Game(4, ['Игрок', 'Бот']);
  for (final point in [0, 1, 6, 5]) {
    manual.colors[point] = 1;
    manual.tap(point);
  }
  check(manual.closablePath?.length == 4, 'a closed draft can be previewed');
  manual.tap(0);
  check(
    manual.scores2[0] == 2 && manual.territories.length == 1,
    'manual contour becomes a wall and counts the square',
  );

  final ring = Game(20, ['Игрок', 'Бот']);
  final wall = [
    for (var x = 0; x < 20; x++) x,
    for (var y = 0; y < 20; y++) y * 21 + 20,
    for (var x = 20; x > 0; x--) 420 + x,
    for (var y = 20; y > 0; y--) y * 21,
  ];
  for (final point in wall.skip(1)) {
    ring.colors[point] = 1;
  }
  ring.tap(0);
  ring.pass();
  check(
    ring.territories.single.wall.length == 80 && ring.scores2[0] == 800,
    'an 80-edge border closes without a depth limit',
  );

  final bot = Game(4, ['Игрок', 'Бот'], active: 1);
  bot.colors[6] = bot.colors[7] = 2;
  bot.playBot(2, Random(8), player: 1);
  check(
    bot.territories.single.player == 1 &&
        bot.active == 0 &&
        bot.moves.length == 1 &&
        bot.colors.where((c) => c == 2).length == 3,
    'bot gets one placement after a capture and gives back the turn',
  );
  try {
    bot.playBot(2, Random(8), player: 1);
    throw StateError('bot played on human turn');
  } on GameRule {
    check(
      bot.active == 0 && bot.moves.length == 1,
      'out-of-turn bot did not mutate the game',
    );
  }

  final demo = Game(4, ['Бот 1', 'Бот 2']);
  demo.colors[6] = demo.colors[7] = 1;
  demo.playBot(2, Random(8), player: 0, grantBonus: true);
  check(
    demo.territories.single.player == 0 && demo.bonusTurn && demo.active == 0,
    'a demo bot keeps the turn after its first capture',
  );
  demo.playBot(2, Random(8), player: demo.active, grantBonus: true);
  check(
    demo.active == 1 && !demo.bonusTurn && demo.moves.length == 2,
    'the second demo bot plays after the bonus turn',
  );
}

Future<void> main() async {
  exerciseTurnRules();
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
    final lookup = await clients[0].call('/friends/find', {
      'id': ' ${ids[1].toLowerCase()} ',
    });
    check(
      lookup['status'] == 'available' &&
          object(lookup['player'])['id'] == ids[1],
      'friend lookup resolves the exact normalized ID',
    );
    for (var i = 0; i < 2; i++) {
      await clients[0].call('/friends/request', {'id': ids[1]});
    }
    final incoming = (await clients[1].call('/friends'))['pending'] as List;
    check(
      object(incoming.single)['id'] == ids[0],
      'recipient gets a single request after a retry',
    );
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

    final timed = await clients[0].call('/rooms/create', {
      'size': 4,
      'turnSeconds': 5,
    });
    final timedId = timed['id'];
    final start = await clients[1].call('/rooms/join', {'room': timedId});
    final initial = Game.fromJson(object(start['game']));
    final draft = await clients[initial.active].call('/rooms/move', {
      'room': timedId,
      'version': start['version'],
      'action': 'tap',
      'vertex': 0,
    });
    final deadline = object(draft['game'])['turnDeadline'] as int;
    check(deadline == initial.turnDeadline, 'draft does not reset the clock');
    await Future<void>.delayed(
      Duration(
        milliseconds: deadline - DateTime.now().millisecondsSinceEpoch + 20,
      ),
    );
    final expired = await clients[initial.active].call('/rooms/move', {
      'room': timedId,
      'version': draft['version'],
      'action': 'pass',
    });
    final next = Game.fromJson(object(expired['game']));
    check(
      next.active == 1 - initial.active &&
          next.colors[0] == 0 &&
          next.moves.single['action'] == 'Пропуск по времени' &&
          next.turnDeadline! > deadline,
      'server rejects late confirmation and starts the next turn',
    );
    final observed = await clients[next.active].call('/rooms/state', {
      'room': timedId,
      'version': draft['version'],
    });
    check(
      observed['version'] == expired['version'],
      'both clients see the same expired turn',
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
    'OK: local turns, native wall capture, online game, turn timeout, end consent, MMR, friends, invitations, history, persistence and LAN guest play.',
  );
}
