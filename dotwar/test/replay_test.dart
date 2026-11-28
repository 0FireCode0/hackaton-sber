import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/home.dart';
import 'package:dotwar/ui/match.dart' show GameBoard;
import 'package:dotwar/ui/replay.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ArchivedSession extends Session {
  _ArchivedSession(this.game);
  final Game game;

  @override
  Future<Json> loadHistory() async => {
    'history': [
      {
        'id': 'game1',
        'time': DateTime(2025, 2, 3, 4, 5).toUtc().toIso8601String(),
        'rated': false,
        'delta': 0,
        'mode': 'Локальная сеть',
        'game': game.toJson(),
      },
    ],
    'notice': 'Сервер недоступен',
  };
}

GameBoard _board(WidgetTester tester) =>
    tester.widget<GameBoard>(find.byType(GameBoard));

ButtonStyleButton _button(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
      ),
    );

void main() {
  testWidgets('history opens a replay with manual steps, autoplay and scores', (
    tester,
  ) async {
    final game = Game(4, ['Аня', 'Борис'], treasures: [0]);
    for (final point in [0, 24, 1, 23]) {
      game.tap(point);
      game.pass(automatic: false);
    }
    game.tap(5);
    game.capture([0, 1, 5]);
    game.proposeEnd(0);
    game.answerEnd(1, true);

    final session = _ArchivedSession(game);
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HistoryPage(session)));
    await tester.pumpAndSettle();
    expect(find.text('Сервер недоступен'), findsOneWidget);
    expect(find.text('Победил Аня · 2 / 0 кл²'), findsOneWidget);
    expect(
      find.text('Обычная · Локальная сеть · Сокровища'),
      findsOneWidget,
    );
    expect(find.text('03.02.2025  04:05'), findsOneWidget);
    await tester.tap(find.text('Аня · Борис'));
    await tester.pumpAndSettle();
    expect(find.text('Разбор партии'), findsOneWidget);
    expect(find.text('Аня · 2 кл²   Борис · 0 кл²'), findsOneWidget);
    await tester.tap(find.text('Воспроизвести партию'));
    await tester.pumpAndSettle();
    expect(find.text('Ходы: 0 из 5'), findsOneWidget);
    expect(find.text('Следующий ход: Аня'), findsOneWidget);
    expect(_board(tester).game.colors, everyElement(0));
    expect(_board(tester).onTap, isNull);

    await tester.tap(find.text('Следующий ход'));
    await tester.pump();
    expect(find.text('Ходы: 1 из 5'), findsOneWidget);
    expect(find.text('Аня · Точка'), findsOneWidget);
    expect(_board(tester).game.colors[0], 1);

    await tester.tap(find.text('Автоповтор'));
    await tester.pump(const Duration(milliseconds: 799));
    expect(find.text('Ходы: 1 из 5'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Ходы: 2 из 5'), findsOneWidget);
    expect(find.text('Борис · Точка'), findsOneWidget);
    await tester.tap(find.text('Пауза'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ходы: 2 из 5'), findsOneWidget);

    await tester.tap(find.text('Автоповтор'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 800));
    }
    expect(find.text('Ходы: 5 из 5'), findsOneWidget);
    expect(find.text('Аня · 2 кл²   Борис · 0 кл²'), findsOneWidget);
    expect(_board(tester).game.scores2, [4, 0]);
    expect(_board(tester).game.colors, game.colors);
    expect(_button(tester, 'Следующий ход').onPressed, isNull);
    expect(_button(tester, 'Автоповтор').onPressed, isNull);

    await tester.tap(find.text('Сначала'));
    await tester.pump();
    await tester.tap(find.text('Автоповтор'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Сначала'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ходы: 0 из 5'), findsOneWidget);
    expect(_board(tester).game.colors, everyElement(0));

    await tester.tap(find.text('Автоповтор'));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Разбор партии'), findsOneWidget);
  });

  testWidgets('legacy replay warns, then shows the actual archived contours', (
    tester,
  ) async {
    final game = Game(4, ['Аня', 'Борис']);
    for (final point in [0, 24, 1, 23]) {
      game.tap(point);
      game.pass(automatic: false);
    }
    game.tap(5);
    game.capture([0, 1, 5]);
    game.moves.last.remove('wall');
    game.pass(automatic: false);
    game.proposeEnd(0);
    game.answerEnd(1, true);

    await tester.pumpWidget(MaterialApp(home: ReplayPage(game)));
    expect(find.textContaining('не сохранились контуры'), findsOneWidget);
    for (var step = 1; step < game.moves.length; step++) {
      await tester.tap(find.text('Следующий ход'));
      await tester.pump();
    }
    expect(_board(tester).game.colors[5], 1);
    expect(_board(tester).game.territories, isEmpty);

    await tester.tap(find.text('Следующий ход'));
    await tester.pump();
    expect(find.text('Итоговая позиция'), findsOneWidget);
    expect(_board(tester).game.territories.single.wall, [0, 1, 5]);
  });

  testWidgets('zero-move games have a static empty replay', (tester) async {
    final game = Game(4, ['Аня', 'Борис'], treasures: [0])
      ..tap(6)
      ..proposeEnd(0)
      ..answerEnd(1, true);

    await tester.pumpWidget(MaterialApp(home: ReplayPage(game)));
    expect(find.text('Ходы: 0 из 0'), findsOneWidget);
    expect(find.text('Партия завершилась до первого хода.'), findsOneWidget);
    expect(_board(tester).game.colors, everyElement(0));
    expect(_board(tester).game.treasures, [0]);
    expect(_button(tester, 'Следующий ход').onPressed, isNull);
    expect(_button(tester, 'Автоповтор').onPressed, isNull);
    expect(_button(tester, 'Сначала').onPressed, isNull);
  });
}
