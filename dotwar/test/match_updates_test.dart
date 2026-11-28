import 'dart:async';

import 'package:dotwar/ui/match.dart';
import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _scoreDifficulty(String player) => find.descendant(
  of: find.ancestor(
    of: find.text(player),
    matching: find.byType(DecoratedBox),
  ).first,
  matching: find.byType(DropdownButtonFormField<int>),
);

void main() {
  testWidgets('unchanged polls only rebuild when clearing a connection error', (
    tester,
  ) async {
    final client = _PollingClient();
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: MatchPage.network(
          {
            'id': 'TEST',
            'version': 1,
            'player': 0,
            'game': Game(4, ['Игрок', 'Соперник']).toJson(),
          },
          client,
          mode: 'Онлайн',
          record: null,
        ),
      ),
    );
    final board = find.byType(GameBoard);
    final beforePoll = tester.widget<GameBoard>(board);
    const interval = Duration(milliseconds: 800);

    await tester.pump(interval);
    expect(client.polls, 1);
    expect(tester.widget<GameBoard>(board), same(beforePoll));

    client.offline = true;
    await tester.pump(interval);
    expect(find.text('Связь потеряна'), findsOneWidget);
    final disconnectedBoard = tester.widget<GameBoard>(board);
    await tester.pump(interval);
    expect(tester.widget<GameBoard>(board), same(disconnectedBoard));

    client.offline = false;
    await tester.pump(interval);
    expect(find.text('Связь потеряна'), findsNothing);
    expect(tester.widget<GameBoard>(board), isNot(same(disconnectedBoard)));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'a bot switched to hard captures twice and hands over after its timed bonus',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final game = _ControlledBotGame(8, ['Игрок', 'Бот'], turnSeconds: 5);
      for (final point in [10, 11, 19, 60, 61, 69]) {
        game.colors[point] = 2;
      }
      await tester.pumpWidget(
        MaterialApp(
          home: MatchPage.local(game, mode: 'Бот', bot: 0, record: null),
        ),
      );

      expect(_scoreDifficulty('Игрок'), findsNothing);
      await tester.tap(_scoreDifficulty('Бот'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сложный').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(GameBoard));
      await tester.pump();
      await tester.tap(find.text('Передать ход'));
      final humanMove = game.moves.single;
      await tester.pump();
      expect(find.text('Бот думает…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 360));
      game.searches.single.result.complete((vertex: 20, wall: [10, 11, 20, 19]));
      await tester.pumpAndSettle();
      final bonusScore = game.scores2[1];
      expect(game.active, 1);
      expect(game.bonusTurn, isTrue);
      expect(game.moves.first, humanMove);
      expect(game.moves.last['wall'], game.territories.single.wall);
      expect(find.text('5 сек.'), findsOneWidget);
      expect(find.text('Дополнительный ход'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 360));
      game.searches[1].result.complete((vertex: 70, wall: [60, 61, 70, 69]));
      await tester.pumpAndSettle();
      expect(game.active, 0);
      expect(game.bonusTurn, isFalse);
      expect(game.moves, hasLength(3));
      expect(game.moves.last['action'], 'Захват');
      expect(game.scores2[1], greaterThan(bonusScore));
      expect(find.text('5 сек.'), findsOneWidget);
      expect(find.text('Дополнительный ход'), findsNothing);
    },
  );

  testWidgets('a late bot result cannot change an expired turn', (
    tester,
  ) async {
    final game = _ControlledBotGame(
      4,
      ['Игрок', 'Бот'],
      active: 1,
      turnSeconds: 5,
    );
    game.colors[6] = game.colors[7] = 2;
    game.bonusTurn = true;
    await tester.pumpWidget(
      MaterialApp(
        home: MatchPage.local(game, mode: 'Бот', bot: 2, record: null),
      ),
    );
    game.turnDeadline = DateTime.now().millisecondsSinceEpoch + 1800;
    await tester.pump(const Duration(milliseconds: 360));
    final search = game.searches.single;
    expect(search.budget.inMilliseconds, inInclusiveRange(1, 1550));
    game.turnDeadline = DateTime.now().millisecondsSinceEpoch - 1;
    search.result.complete((vertex: 12, wall: [6, 7, 12]));
    await tester.pump();

    final next = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    expect(next.active, 0);
    expect(next.bonusTurn, isFalse);
    expect(next.moves.single['action'], 'Пропуск по времени');
    expect(next.territories, isEmpty);
    expect(next.colors.where((color) => color == 2), hasLength(2));
  });

  testWidgets('demo starts automatically and discards moves on pause and rewind', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final game = _ControlledBotGame(4, ['Бот 1', 'Бот 2']);
    game.colors[6] = game.colors[7] = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: MatchPage.local(
          game,
          mode: 'Демонстрация',
          demoLevels: const [2, 2],
          demoDelay: 400,
          record: null,
        ),
      ),
    );
    game.searches.single.result.complete((vertex: 12, wall: [6, 7, 12]));
    await tester.pump();
    final board = find.byType(GameBoard);
    final first = tester.widget<GameBoard>(board).game;
    expect(first.moves.single['wall'], first.territories.single.wall);
    await tester.pump(const Duration(milliseconds: 400));
    final move = (vertex: game.colors.indexOf(0), wall: null);
    await tester.tap(find.byTooltip('Пауза'));
    game.searches[1].result.complete(move);
    await tester.pump();
    expect(game.moves, hasLength(1));

    await tester.tap(find.text('Ход вперёд'));
    await tester.pump();
    await tester.tap(find.text('Ход назад'));
    game.searches[2].result.complete(move);
    await tester.pump();
    expect(tester.widget<GameBoard>(board).game.moves, isEmpty);

    await tester.tap(find.text('Ход вперёд'));
    await tester.pump();
    final replay = tester.widget<GameBoard>(board).game;
    expect(replay.moves.single['wall'], first.moves.single['wall']);
    expect(game.moves, hasLength(1));

    await tester.tap(_scoreDifficulty('Бот 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Средний').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ход вперёд'));
    await tester.pump();
    final discarded = game.searches[3].result;
    await tester.tap(_scoreDifficulty('Бот 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Лёгкий').last);
    await tester.pumpAndSettle();
    expect(game.moves, hasLength(2));
    final replacement = game.moves.last;
    discarded.complete(move);
    await tester.pumpAndSettle();
    expect(game.moves, hasLength(2));
    expect(game.moves.last, same(replacement));

    await tester.tap(find.text('Ход вперёд'));
    await tester.pumpAndSettle();
    expect(game.moves, hasLength(3));
    expect(game.moves.last['player'], 1);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('demo turn limit skips a stalled bot and ignores its late move', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final game = _ControlledBotGame(4, ['Бот 1', 'Бот 2'], turnSeconds: 5);
    await tester.pumpWidget(
      MaterialApp(
        home: MatchPage.local(
          game,
          mode: 'Демонстрация',
          demoLevels: const [2, 2],
          demoDelay: 400,
          record: null,
        ),
      ),
    );
    final lateMove = game.searches.single.result;
    expect(find.text('5 сек.'), findsOneWidget);
    game.turnDeadline = DateTime.now().millisecondsSinceEpoch + 1500;
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('2 сек.'), findsOneWidget);

    game.turnDeadline = DateTime.now().millisecondsSinceEpoch - 1;
    await tester.pump(const Duration(milliseconds: 200));
    final board = find.byType(GameBoard);
    final frame = tester.widget<GameBoard>(board).game;
    expect(frame.active, 1);
    expect(frame.moves.single['action'], 'Пропуск по времени');
    expect(find.text('5 сек.'), findsOneWidget);

    lateMove.complete((vertex: 0, wall: null));
    await tester.pump();
    expect(game.moves, hasLength(1));
    expect(game.colors[0], 0);
    await tester.pump(const Duration(milliseconds: 400));
    final nextMove = game.searches[1].result;
    await tester.tap(find.byTooltip('Пауза'));
    game.turnDeadline = DateTime.now().millisecondsSinceEpoch - 1;
    await tester.pump(const Duration(seconds: 6));
    expect(game.moves, hasLength(1));
    nextMove.complete((vertex: 1, wall: null));
    await tester.pump();
    expect(game.colors[1], 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _ControlledBotGame extends Game {
  _ControlledBotGame(super.size, super.players, {super.active, super.turnSeconds});

  final searches = <({Duration budget, Completer<BotMove> result})>[];

  @override
  Future<BotMove> planHardBot({
    Duration budget = const Duration(seconds: 2),
  }) {
    final result = Completer<BotMove>();
    searches.add((budget: budget, result: result));
    return result.future;
  }
}

class _PollingClient extends DotWarClient {
  _PollingClient() : super.local(DotWarServer(lanOnly: true));

  int polls = 0;
  bool offline = false;

  @override
  Future<Json> call(String route, [Json data = const {}]) async {
    expect(route, '/rooms/state');
    polls++;
    if (offline) throw const ApiError('Связь потеряна');
    return {'unchanged': true};
  }
}
