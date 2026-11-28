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
    'bot captures a territory in the background and returns the turn',
    (tester) async {
      final game = Game(4, ['Игрок', 'Бот'], active: 1);
      game.colors[6] = game.colors[7] = 2;
      await tester.pumpWidget(
        MaterialApp(
          home: MatchPage.local(game, mode: 'Бот', bot: 2, record: null),
        ),
      );
      final board = find.byType(GameBoard);
      expect(find.text('Бот думает…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 360));
      // The isolate runs on real time, while the widget timer uses fake time.
      for (
        var i = 0;
        i < 50 && tester.widget<GameBoard>(board).game.active == 1;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      final next = tester.widget<GameBoard>(board).game;
      expect(next.active, 0);
      expect(next.moves, hasLength(1));
      expect(next.territories.single.player, 1);
    },
  );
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
