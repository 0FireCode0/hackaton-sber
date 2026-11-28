import 'package:dotwar/ui/match.dart';
import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
    'bot captures twice and hands over after its one timed bonus move',
    (tester) async {
      final game = Game(8, ['Игрок', 'Бот'], turnSeconds: 5)
        ..tap(0)
        ..pass(automatic: false);
      for (final point in [10, 11, 60, 61]) {
        game.colors[point] = 2;
      }
      await tester.pumpWidget(
        MaterialApp(
          home: MatchPage.local(game, mode: 'Бот', bot: 2, record: null),
        ),
      );
      final board = find.byType(GameBoard);
      Game position() => tester.widget<GameBoard>(board).game;
      Future<void> waitForMove(int count) async {
        await tester.pump(const Duration(milliseconds: 360));
        // The isolate runs on real time, while the widget timer uses fake time.
        for (var i = 0; i < 150 && position().moves.length < count; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
      }

      expect(find.text('Бот думает…'), findsOneWidget);
      await waitForMove(2);
      final bonus = position();
      expect(bonus.active, 1);
      expect(bonus.bonusTurn, isTrue);
      expect(bonus.moves.first, game.moves.single);
      expect(bonus.moves.last['wall'], bonus.territories.single.wall);
      expect(bonus.secondsRemaining(DateTime.now()), 5);
      expect(find.text('Дополнительный ход'), findsOneWidget);

      await waitForMove(3);
      final next = position();
      expect(next.active, 0);
      expect(next.bonusTurn, isFalse);
      expect(next.moves, hasLength(3));
      expect(next.moves.last['action'], 'Захват');
      expect(next.scores2[1], greaterThan(bonus.scores2[1]));
      expect(next.secondsRemaining(DateTime.now()), 5);
    },
  );

  testWidgets('a late bot result cannot change an expired turn', (
    tester,
  ) async {
    final game = Game(4, ['Игрок', 'Бот'], active: 1, turnSeconds: 5);
    game.colors[6] = game.colors[7] = 2;
    game.bonusTurn = true;
    await tester.pumpWidget(
      MaterialApp(
        home: MatchPage.local(game, mode: 'Бот', bot: 2, record: null),
      ),
    );
    await tester.pump(const Duration(milliseconds: 360));
    game.turnDeadline = DateTime.now().millisecondsSinceEpoch - 1;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 1200));

    final next = tester.widget<GameBoard>(find.byType(GameBoard)).game;
    expect(next.active, 0);
    expect(next.bonusTurn, isFalse);
    expect(next.moves.single['action'], 'Пропуск по времени');
    expect(next.territories, isEmpty);
    expect(next.colors.where((color) => color == 2), hasLength(2));
  });

  testWidgets('demo starts by itself and displays bot walls', (tester) async {
    final game = Game(4, ['Бот 1', 'Бот 2']);
    game.colors[6] = game.colors[7] = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: MatchPage.local(
          game,
          mode: 'Демонстрация',
          demoLevels: const [0, 2],
          demoDelay: 400,
          record: null,
        ),
      ),
    );
    final board = find.byType(GameBoard);
    final first = tester.widget<GameBoard>(board).game;
    expect(first.moves.single['wall'], first.territories.single.wall);
    await tester.pump(const Duration(milliseconds: 400));
    final next = tester.widget<GameBoard>(board).game;
    expect(next.moves, hasLength(2));
    expect(next.moves.last['player'], 0);
    expect(next.active, 1);
    expect(next.territories, isNotEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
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
