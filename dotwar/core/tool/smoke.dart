import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';

void check(bool accepted, String step) {
  if (!accepted) throw StateError(step);
}

Future<void> expectApiError(Future<Json> action, int status, String step) async {
  try {
    await action;
  } on ApiError catch (error) {
    check(error.status == status, '$step: ${error.status} $error');
    return;
  }
  throw StateError(step);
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
  check(
    manual.bonusTurn && manual.active == 0,
    'closing an existing wall manually leaves the bonus with its owner',
  );
  final rivalWall = Game(4, ['Первый', 'Второй']);
  for (final point in [0, 1, 5]) {
    rivalWall.colors[point] = 2;
  }
  try {
    rivalWall.capture([0, 1, 5]);
    throw StateError('claiming a rival wall was accepted');
  } on GameRule {
    check(
      rivalWall.moves.isEmpty && rivalWall.territories.isEmpty,
      'rejecting a rival wall does not score or consume a turn',
    );
  }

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
  bot.playBot(1, Random(8), player: 1);
  check(
    bot.territories.single.player == 1 &&
        bot.active == 1 &&
        bot.bonusTurn &&
        bot.moves.length == 1 &&
        bot.colors.where((c) => c == 2).length == 3,
    'a normal bot capture grants the same bonus as a human capture',
  );
  bot.playBot(1, Random(8), player: 1);
  check(
    bot.active == 0 && !bot.bonusTurn && bot.moves.length == 2,
    'the bot yields after its one bonus turn',
  );
  try {
    bot.playBot(1, Random(8), player: 1);
    throw StateError('bot played on human turn');
  } on GameRule {
    check(
      bot.active == 0 && bot.moves.length == 2,
      'out-of-turn bot did not mutate the game',
    );
  }

  final demo = Game(4, ['Бот 1', 'Бот 2']);
  for (final point in [0, 1, 5, 19, 23, 24]) {
    demo.colors[point] = 1;
  }
  demo.colors[6] = demo.colors[18] = 2;
  demo.applyBotMove((vertex: null, wall: [0, 1, 5]), player: 0);
  check(
    demo.territories.single.player == 0 && demo.bonusTurn && demo.active == 0,
    'a demo bot keeps the turn after its first capture',
  );
  demo.applyBotMove((vertex: null, wall: [19, 23, 24]), player: 0);
  check(
    demo.active == 1 &&
        !demo.bonusTurn &&
        demo.territories.length == 2 &&
        demo.moves.length == 2 &&
        demo.moves.last['action'] == 'Захват',
    'an already planned capture on the bonus cannot chain another turn',
  );
}

void exerciseTurnClock() {
  check(
    Game.validTurnSeconds(0) &&
        Game.validTurnSeconds(5) &&
        Game.validTurnSeconds(120) &&
        !Game.validTurnSeconds(4) &&
        !Game.validTurnSeconds(121),
    'turn limit permits untimed and 5 to 120 seconds',
  );

  final now = DateTime.utc(2026);
  final deadline = now.add(const Duration(seconds: 5));
  final game = Game.withTreasures(
    4,
    ['Первый', 'Второй'],
    turnSeconds: 5,
    random: Random(7),
  );
  game.restartClock(now);
  game.tap(0);
  game.proposeEnd(1);
  final before = deadline.subtract(const Duration(milliseconds: 1));
  check(
    game.secondsRemaining(now) == 5 &&
        game.secondsRemaining(before) == 1 &&
        !game.expireTurn(before) &&
        game.turnDeadline == deadline.millisecondsSinceEpoch,
    'draft and end proposal leave the original countdown running',
  );
  final restored = Game.fromJson(object(jsonDecode(jsonEncode(game.toJson()))));
  check(
    restored.turnSeconds == 5 &&
        restored.turnDeadline == game.turnDeadline &&
        restored.treasures.join(',') == game.treasures.join(',') &&
        restored.expireTurn(deadline),
    'persisted clock expires exactly on its deadline without moving treasure',
  );
  final timeout = restored.moves.single;
  check(
    restored.active == 1 &&
        restored.placed == null &&
        restored.path.isEmpty &&
        restored.colors[0] == 0 &&
        restored.endRequestedBy == null &&
        !restored.bonusTurn &&
        restored.secondsRemaining(deadline) == 5 &&
        !restored.expireTurn(deadline) &&
        timeout['action'] == 'Пропуск по времени' &&
        timeout['quality'] == 'Время вышло' &&
        timeout['player'] == 0 &&
        timeout['vertex'] == null &&
        (timeout['evaluation'] as List).join(',') == '0.5,0.5' &&
        (timeout['scores2'] as List).join(',') == '0,0',
    'timeout clears the draft and proposal, reports it, and grants a full turn',
  );
  restored.tap(24);
  restored.pass(automatic: false);
  final replay = GameReplay(restored)..next();
  check(
    replay.exact &&
        replay.position.colors.every((color) => color == 0) &&
        replay.position.active == 1 &&
        replay.position.turnSeconds == 5 &&
        replay.position.turnDeadline == null,
    'replayed timeout moves the turn without a dot or a live timer',
  );

  final bonus = Game(4, ['Первый', 'Второй'], turnSeconds: 5);
  bonus.colors[0] = bonus.colors[1] = 1;
  bonus.restartClock(DateTime.now().subtract(const Duration(seconds: 2)));
  final originalDeadline = bonus.turnDeadline!;
  bonus.tap(5);
  bonus.pass();
  check(
    bonus.active == 0 && bonus.bonusTurn && bonus.turnDeadline! > originalDeadline,
    'a capture starts a fresh clock for the human bonus turn',
  );
  check(
    bonus.expireTurn(DateTime.fromMillisecondsSinceEpoch(bonus.turnDeadline!)) &&
        bonus.active == 1 &&
        !bonus.bonusTurn,
    'timing out a bonus passes the turn to the next player',
  );

  final demo = Game(4, ['Бот 1', 'Бот 2'], turnSeconds: 5);
  demo.tap(0);
  demo.proposeEnd(1);
  demo.finishDemo();
  demo.restartClock(now);
  check(
    demo.finished &&
        demo.finishReason == 'Демонстрация остановлена' &&
        demo.turnDeadline == null &&
        demo.colors[0] == 0 &&
        demo.endRequestedBy == null &&
        demo.moves.isEmpty &&
        !demo.expireTurn(deadline),
    'stopping demo discards pending actions and permanently stops its clock',
  );

  final full = Game(4, ['Первый', 'Второй'], turnSeconds: 5);
  full.colors.fillRange(0, 24, 1);
  full.tap(24);
  full.pass(automatic: false);
  check(
    full.finished &&
        full.turnDeadline == null &&
        full.finishReason == 'Нет свободных пересечений',
    'filling the board finishes without starting another clock',
  );
}

const hardBotSmokeBudget = Duration(milliseconds: 35);

Future<void> exerciseHardBot() async {
  final weighted = Game(4, ['Бот', 'Игрок'], treasures: [0]);
  weighted.colors.fillRange(0, weighted.colors.length, 2);
  for (final point in [0, 1, 6]) {
    weighted.colors[point] = 1;
  }
  weighted.colors[5] = 0;
  weighted.capture([0, 1, 6]);
  weighted.playBot(2, Random(8), player: 0, budget: hardBotSmokeBudget);
  final move = weighted.moves.last;
  check(
    weighted.territories.single.wall.length == 4 &&
        weighted.scores2[0] == 10 &&
        move['gained2'] == 6 &&
        move['vertex'] == 5 &&
        weighted.finished &&
        !weighted.bonusTurn,
    'hard bot completes a treasure and only scores the new area on the bonus',
  );

  final capture = Game(6, ['Бот', 'Игрок']);
  capture.colors.fillRange(0, capture.colors.length, 2);
  for (final point in [1, 9, 15]) {
    capture.colors[point] = 1;
  }
  capture.colors[7] = 0;
  capture.playBot(2, Random(8), player: 0, budget: hardBotSmokeBudget);
  check(
    capture.scores2[0] == 4 &&
        capture.colors[8] == 1 &&
        capture.moves.single['taken'] == 1 &&
        capture.finished &&
        !capture.bonusTurn,
    'hard bot recognizes an immediate diamond capture instead of a quiet finish',
  );

  final timed = Game(4, ['Бот', 'Игрок'], treasures: [0], turnSeconds: 5);
  timed.colors[0] = timed.colors[1] = timed.colors[5] = 1;
  timed.colors[6] = 2; // No free point can close a wall with these allies.
  timed.restartClock(DateTime.now().subtract(const Duration(seconds: 2)));
  final deadline = timed.turnDeadline!;
  final before = jsonEncode(timed.toJson());
  final planning = timed.planHardBot(budget: hardBotSmokeBudget);
  check(jsonEncode(timed.toJson()) == before, 'starting search is read-only');
  final plan = await planning;
  check(jsonEncode(timed.toJson()) == before, 'isolate search is read-only');
  final wall = plan.wall;
  check(
    plan.vertex == null &&
        wall != null &&
        wall.length == 3 &&
        wall.toSet().containsAll([0, 1, 5]),
    'hard bot finds the legal wall made entirely of existing points',
  );

  final expired = Game.fromJson(timed.toJson());
  final pending = expired.planHardBot(budget: hardBotSmokeBudget);
  check(
    expired.expireTurn(DateTime.fromMillisecondsSinceEpoch(deadline)),
    'the live clock can expire while the bot search is pending',
  );
  final stale = await pending;
  final afterTimeout = jsonEncode(expired.toJson());
  try {
    expired.applyBotMove(stale, player: 0);
    throw StateError('an expired bot turn was allowed to move');
  } on GameRule {
    check(
      jsonEncode(expired.toJson()) == afterTimeout &&
          expired.active == 1 &&
          !expired.bonusTurn &&
          expired.moves.single['action'] == 'Пропуск по времени',
      'an old plan cannot alter the state after the bot times out',
    );
  }

  timed.applyBotMove(plan, player: 0);
  check(
    timed.territories.single.area2 == 4 &&
        timed.scores2[0] == 4 &&
        timed.moves.single['vertex'] == null &&
        timed.colors.where((color) => color == 1).length == 3 &&
        timed.active == 0 &&
        timed.bonusTurn &&
        timed.turnDeadline! > deadline,
    'existing-point capture uses normal scoring, grants a bonus and renews the clock',
  );
  check(
    timed.expireTurn(DateTime.fromMillisecondsSinceEpoch(timed.turnDeadline!)) &&
        timed.active == 1 &&
        !timed.bonusTurn,
    'the bot bonus expires and passes the turn without another capture',
  );
}

void exerciseTreasureReplay() {
  final generated = Game.withTreasures(10, ['Первый', 'Второй'], random: Random(7));
  check(
    generated.treasures.length == 10 &&
        generated.treasures.toSet().length == 10 &&
        generated.treasures.every((cell) => cell >= 0 && cell < 100),
    'random treasure layout uses distinct cells, never vertices',
  );
  final game = Game(4, ['Первый', 'Второй'], treasures: [0, 1]);
  void place(int point) {
    game.tap(point);
    game.pass(automatic: false);
  }

  place(0);
  place(24);
  place(1);
  place(23);
  game.tap(5);
  game.capture([0, 1, 5]);
  check(game.scores2[0] == 4, 'half of a treasure cell is worth two');
  game.pass();
  place(22);
  game.tap(6);
  game.capture([0, 1, 6, 5]);
  final replacement = game.moves.last;
  check(
    game.territories.length == 1 &&
        game.scores2[0] == 10 &&
        replacement['gained2'] == 6 &&
        replacement['quality'] == 'Замечательный ход' &&
        (replacement['scores2'] as List).join(',') == '10,0' &&
        (replacement['evaluation'] as List).length == 2,
    'full treasure replaces the half, and adjacent treasure stays unclaimed',
  );
  game.pass();
  game.proposeEnd(0);
  game.answerEnd(1, true);

  final saved = object(jsonDecode(jsonEncode(game.toJson())));
  final finalGame = Game.fromJson(saved);
  final replay = GameReplay(finalGame);
  check(
    replay.exact &&
        replay.position.treasures.join(',') == '0,1' &&
        replay.position.colors.every((color) => color == 0),
    'replay starts on the same treasure layout without game pieces',
  );
  for (var i = 0; i < 5; i++) {
    replay.next();
  }
  check(
    replay.position.scores2.join(',') == '4,0' &&
        replay.position.territories.single.wall.join(',') == '0,1,5' &&
        replay.position.bonusTurn &&
        replay.position.colors[6] == 0,
    'replay restores a half-cell capture no longer on the final board',
  );
  replay.next();
  check(
    replay.position.active == 1 && replay.position.scores2[0] == 4,
    'replay shows a passed bonus turn without placing a dot',
  );
  replay.next();
  replay.next();
  check(
    replay.position.territories.single.wall.join(',') == '0,1,6,5' &&
        replay.position.scores2[0] == 10,
    'replay replaces captured territory and keeps the weighted score',
  );
  replay.next();
  replay.next();
  check(
    replay.step == game.moves.length &&
        replay.position.finished &&
        replay.position.winners.single == 0,
    'replay stops at the archived result',
  );
  replay.reset();
  check(
    replay.step == 0 && replay.position.territories.isEmpty,
    'restart clears the replay position',
  );

  final rArchive = object(jsonDecode(jsonEncode(saved)));
  for (final entry in rArchive['moves'] as List) {
    final move = entry as Map;
    if (move['action'] != 'Захват') continue;
    move['territory'] = {
      'wall': move.remove('wall'),
      'area2': move.remove('area2'),
      'player': move['player'],
    };
    if ((move.remove('removed') as List).isNotEmpty) {
      move['replacedWalls'] = ['0,1,5'];
    }
  }
  final archivedRReplay = GameReplay(Game.fromJson(rArchive));
  for (var i = 0; i < 5; i++) {
    archivedRReplay.next();
  }
  check(
    archivedRReplay.exact &&
        archivedRReplay.position.territories.single.wall.join(',') == '0,1,5' &&
        archivedRReplay.position.scores2[0] == 4,
    'R archive replays its nested territory exactly',
  );
  for (var i = 0; i < 3; i++) {
    archivedRReplay.next();
  }
  check(
    archivedRReplay.position.territories.single.wall.join(',') == '0,1,6,5' &&
        archivedRReplay.position.scores2[0] == 10,
    'R archive removes its previous contour using the recorded wall path',
  );

  for (final move in saved['moves'] as List) {
    (move as Map).remove('wall');
  }
  final legacy = GameReplay(Game.fromJson(saved));
  for (var i = 0; i < 5; i++) {
    legacy.next();
  }
  check(
    !legacy.exact &&
        legacy.position.colors[5] == 1 &&
        legacy.position.territories.isEmpty,
    'legacy replay shows recorded points without inventing missing walls',
  );
  while (legacy.step < game.moves.length) {
    legacy.next();
  }
  check(
    legacy.position.scores2[0] == 10,
    'legacy replay ends on the actual archived board',
  );
}

void exerciseLegacyThreePlayerReplay() {
  const players = ['Первый', 'Второй', 'Третий'];
  try {
    Game(4, players);
    throw StateError('new three-player games must be rejected');
  } on GameRule {
    // Old archives are still readable even though this mode cannot start.
  }
  final snapshot = Game(4, players.take(2).toList()).toJson();
  final archived = Game.fromJson({
    ...snapshot,
    'players': players,
    'active': 2,
    'finished': true,
    'colors': [1, 2, 3, ...List.filled(22, 0)],
    'moves': [
      for (var i = 0; i < players.length; i++)
        {'player': i, 'vertex': i, 'action': 'Точка'},
    ],
  });
  check(
    archived.finished && archived.players[archived.active] == players.last,
    'old three-player match still loads from history',
  );
  final replay = GameReplay(archived);
  replay.next();
  replay.next();
  check(
    replay.exact &&
        replay.position.players[replay.position.active] == players.last &&
        replay.position.colors[2] == 0,
    'a replay still shows the third player before their turn',
  );
  replay.next();
  check(
    replay.position.finished && replay.position.colors[2] == 3,
    'legacy three-player replays end on the archived board',
  );
}

Future<void> main() async {
  exerciseTurnRules();
  exerciseTurnClock();
  await exerciseHardBot();
  exerciseTreasureReplay();
  exerciseLegacyThreePlayerReplay();
  final then = Game(4, ['Ход 1', 'Ход 2']);
  then.tap(0);
  then.cancel();
  check(then.colors[0] == 0 && then.active == 0, 'reverted local move');
  then.tap(0);
  then.tap(0);
  then.tap(24);
  then.pass();
  check(then.active == 0, 'turn rotation for two players');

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
      final registration = {
        'login': 'player$i',
        'email': 'player$i@example.test',
        'password': 'temporary-password-$i',
      };
      final auth = await client.call('/register', registration);
      check(
        object(auth['profile'])['email'] == registration['email'] &&
            auth['recovery'] is String,
        'direct registration returns the account and its recovery code',
      );
      await expectApiError(
        client.call('/register', {...registration, 'login': 'duplicate$i'}),
        409,
        'registration does not allow a duplicate email',
      );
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
    final ranking = (await clients[first].call('/rating'))['players'] as List;
    final winner = object(ranking[0]), runnerUp = object(ranking[1]);
    check(
      winner['id'] == ids[first] &&
          winner['mmr'] == 125 &&
          winner['place'] == 1 &&
          runnerUp['id'] == ids[1 - first] &&
          runnerUp['mmr'] == 75 &&
          runnerUp['place'] == 2,
      'top ranking orders the winner and runner-up by updated MMR',
    );
    final historyEntry =
        ((await clients[first].call('/history'))['history'] as List).single;
    final report = Game.fromJson(object(historyEntry['game'])).moves;
    final last = report.last;
    check(
      historyEntry['rated'] == true &&
          report.length == 5 &&
          last['gained2'] == 1 &&
          (last['scores2'] as List)[first] == 1 &&
          (last['evaluation'] as List).length == 2,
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
    await exercisePresence(
      restarted,
      clients[first].token!,
      clients[1 - first].token!,
    );
    final archived = [
      for (final client in clients)
        object(
          ((await restarted.dispatch('/history', {}, client.token))['history']
                  as List)
              .single,
        ),
    ];
    check(
      archived.every((entry) {
        final game = Game.fromJson(object(entry['game']));
        final replay = GameReplay(game);
        return entry['id'] == id &&
            DateTime.tryParse(entry['time'] as String) != null &&
            game.players.join(',') == 'Игрок 1,Игрок 2' &&
            game.winners.single == first &&
            replay.exact;
      }),
      'both participants can open the archived result after server restart',
    );

    await exerciseLan(File('${directory.path}/device.json'));

    final timed = await clients[0].call('/rooms/create', {
      'size': 4,
      'turnSeconds': 5,
      'treasures': true,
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
    check(
      initial.turnSeconds == 5 &&
          initial.treasures.isNotEmpty &&
          deadline == initial.turnDeadline,
      'timed treasure room starts a clock that drafting does not reset',
    );
    final reloaded = DotWarServer(file: state);
    await reloaded.load();
    final reloadedRoom = await reloaded.dispatch(
      '/rooms/state',
      {'room': timedId},
      clients[initial.active].token,
    );
    final reloadedGame = Game.fromJson(object(reloadedRoom['game']));
    check(
      reloadedRoom['version'] == draft['version'] &&
          reloadedGame.turnSeconds == 5 &&
          reloadedGame.turnDeadline == deadline &&
          reloadedGame.placed == 0 &&
          reloadedGame.treasures.join(',') == initial.treasures.join(','),
      'server restart preserves the current deadline, draft and treasure layout',
    );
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
          next.moves.single['vertex'] == null &&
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

  stdout.writeln(
    'OK: direct registration, turns, bots, weighted treasure capture, replay, online and LAN games, turn timeout, history, ranking, friends and persistence.',
  );
}

Future<void> exercisePresence(
  DotWarServer server,
  String observerToken,
  String friendToken,
) async {
  await server.listen(InternetAddress.loopbackIPv4, 0);
  final uri = Uri.parse('http://127.0.0.1:${server.port}');
  final observer = DotWarClient.network(uri)..token = observerToken;
  final friend = DotWarClient.network(uri);

  Future<Object?> friendOnline(DotWarClient client) async {
    final list = (await client.call('/friends'))['friends'] as List;
    return object(list.single)['online'];
  }

  try {
    check(
      await friendOnline(observer) == false,
      'presence starts offline after a server restart',
    );
    for (final token in [null, '!' * 48]) {
      friend.token = token;
      check(
        (await friend.call('/health'))['status'] == 'ok' &&
            await friendOnline(observer) == false,
        'anonymous or invalid health checks do not mark a friend online',
      );
    }
    friend.token = friendToken;
    await friend.call('/health');
    check(
      await friendOnline(observer) == true,
      'an authenticated HTTP health heartbeat marks a friend online',
    );
    check(
      await friendOnline(friend) == true,
      'ordinary authenticated requests also mark the caller online',
    );
  } finally {
    observer.close();
    friend.close();
    await server.close();
  }
}

Future<void> exerciseLan(File deviceFile) async {
  final lan = DotWarServer(lanOnly: true);
  final host = DotWarClient.local(lan), guest = DotWarClient.local(lan);
  host.token =
      (await host.call('/lan/session', {'name': 'Хост'}))['token'] as String;
  guest.token =
      (await guest.call('/lan/session', {'name': 'Гость'}))['token'] as String;
  final room = await host.call('/rooms/create', {
    'size': 4,
    'rated': true,
    'treasures': true,
  });
  final started = await guest.call('/rooms/join', {'room': room['id']});
  check(
    started['rated'] == false && started['game'] != null,
    'LAN game uses guest identities and no rating',
  );
  final shared = await host.call('/rooms/state', {'room': room['id']});
  final treasureLayout = Game.fromJson(object(started['game'])).treasures;
  check(
    treasureLayout.isNotEmpty &&
        treasureLayout.join(',') ==
            Game.fromJson(object(shared['game'])).treasures.join(','),
    'LAN host and guest use the same treasure layout',
  );
  final offered = await host.call('/rooms/move', {
    'room': room['id'],
    'version': shared['version'],
    'action': 'end',
  });
  final finished = await guest.call('/rooms/move', {
    'room': room['id'],
    'version': offered['version'],
    'action': 'accept',
  });
  final observed = await host.call('/rooms/state', {'room': room['id']});
  final archiveId = finished['archiveId'] as String;
  final finishedAt = finished['finishedAt'] as String;
  check(
    observed['archiveId'] == archiveId &&
        observed['finishedAt'] == finishedAt &&
        DateTime.tryParse(finishedAt) != null,
    'both LAN devices receive the same archival identity and end time',
  );
  for (final snapshot in [observed, finished]) {
    final archived = Game.fromJson(object(snapshot['game']));
    check(
      archived.finished &&
          archived.winners.length == 2 &&
          archived.players.join(',') == 'Хост,Гость' &&
          archived.treasures.join(',') == treasureLayout.join(','),
      'both LAN participants receive the final board to archive on device',
    );
  }
  final device = DotWarServer(file: deviceFile);
  final local = await device.startDeviceSession('Хост', null);
  final token = local['token'] as String;
  final record = {
    'id': archiveId,
    'time': finishedAt,
    'mode': 'Локальная сеть',
    'game': observed['game'],
  };
  for (var i = 0; i < 2; i++) {
    await device.dispatch(
      '/history/local',
      record,
      token,
      localHistoryOwner: 'scope-a',
    );
  }
  host.close();
  guest.close();
  await lan.close();
  final restarted = DotWarServer(file: deviceFile);
  await restarted.load();
  Future<List> history(String? owner) async {
    final data = await restarted.dispatch(
      '/history',
      {},
      token,
      localHistoryOwner: owner,
    );
    return data['history'] as List;
  }
  final recovered = object((await history('scope-a')).single);
  check(
    recovered['id'] == archiveId &&
        recovered['time'] == finishedAt &&
        jsonEncode(recovered['game']) == jsonEncode(observed['game']),
    'LAN history survives a device restart without the host or duplicate rows',
  );
  check(
    (await history('scope-b')).isEmpty && (await history(null)).isEmpty,
    'an archived LAN game is not visible in another account',
  );
}
