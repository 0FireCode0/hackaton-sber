import 'dart:ui' as ui;

import 'package:dotwar/main.dart';
import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/design.dart';
import 'package:dotwar/ui/home.dart';
import 'package:dotwar/ui/match.dart';
import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void setScreen(WidgetTester tester, Size screen) {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'login, registration, profile and modes at phone size, dark=$dark',
      (tester) async {
        setScreen(tester, const Size(390, 844));
        final session = Session()..loading = false;
        session.settings['dark'] = dark;
        await tester.pumpWidget(DotWarApp(session));
        expect(find.text('Вход'), findsOneWidget);
        expect(find.text('Почта или логин'), findsOneWidget);
        await tester.tap(find.text('Зарегистрироваться'));
        await tester.pumpAndSettle();
        expect(find.text('Регистрация'), findsOneWidget);
        expect(find.text('Повторите пароль'), findsOneWidget);
        expect(tester.takeException(), isNull);

        session.profile = {'name': '', 'allowInvites': true};
        await tester.pumpWidget(DotWarApp(session));
        await tester.pumpAndSettle();
        expect(find.text('Настройка профиля'), findsOneWidget);
        expect(find.byTooltip('Выбрать фото'), findsOneWidget);
        expect(tester.takeException(), isNull);

        session.profile = {'name': 'Рома', 'allowInvites': true};
        await tester.pumpWidget(DotWarApp(session));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Играть'));
        await tester.pumpAndSettle();
        expect(find.text('На одном устройстве'), findsOneWidget);
        expect(find.text('По локальной сети'), findsOneWidget);
        expect(find.text('Через интернет'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('local play uses board and passes turn on a desktop', (
    tester,
  ) async {
    setScreen(tester, const Size(1024, 768));
    final session = Session()
      ..loading = false
      ..profile = {'name': 'Рома'};
    await tester.pumpWidget(DotWarApp(session));
    await tester.tap(find.text('Играть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('На одном устройстве'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Начать игру'));
    await tester.pumpAndSettle();
    expect(find.text('Ходит Рома'), findsOneWidget);
    final board = find.byType(GameBoard);
    expect(
      tester.getCenter(board).dx,
      lessThan(tester.getCenter(find.text('Передать ход')).dx),
    );
    await tester.tapAt(tester.getTopLeft(board) + const Offset(32, 32));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Передать ход'));
    await tester.tap(find.text('Передать ход'));
    await tester.pumpAndSettle();
    expect(find.text('Ходит Игрок 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a small phone fits the board and the full-width turn button', (
    tester,
  ) async {
    setScreen(tester, const Size(360, 600));
    final game = Game(20, ['Игрок 1', 'Игрок 2']);
    await tester.pumpWidget(
      MaterialApp(home: MatchPage.local(game, mode: 'Матч', record: null)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsNothing);
    expect(find.text('Отменить'), findsNothing);
    final button = find.ancestor(
      of: find.text('Передать ход'),
      matching: find.byType(FilledButton),
    );
    expect(tester.getSize(button).width, greaterThan(320));
    expect(tester.getBottomRight(button).dy, lessThan(600));
    final board = find.byType(GameBoard);
    final origin = tester.getTopLeft(board);
    await tester.tapAt(origin + const Offset(16, 16));
    await tester.pump();
    await tester.tapAt(origin + const Offset(44, 44));
    await tester.pump();
    expect(game.colors.where((color) => color != 0).length, 1);
    await tester.tap(find.text('Передать ход'));
    await tester.pumpAndSettle();
    expect(game.active, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('friend ID remains editable without an online account', (
    tester,
  ) async {
    final server = DotWarServer();
    final credentials = await server.startDeviceSession('Рома', null);
    final session = Session()
      ..loading = false
      ..client = (DotWarClient.local(server)
        ..token = credentials['token'] as String)
      ..profile = object(credentials['profile']);
    await tester.pumpWidget(MaterialApp(home: FriendsPage(session)));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    await tester.enterText(field, 'ABCD1234');
    expect(find.text('ABCD1234'), findsOneWidget);
    await tester.tap(find.text('Добавить по ID'));
    await tester.pumpAndSettle();
    expect(
      find.text('Для отправки запроса нужно подключение к интернету'),
      findsOneWidget,
    );
  });

  testWidgets('a captured dot keeps its placement color in saved games', (
    tester,
  ) async {
    final saved = Game(4, ['Чёрные', 'Красные']);
    const wall = [0, 1, 2, 7, 12, 11, 10, 5];
    for (final vertex in [...wall, 6]) {
      saved.colors[vertex] = 1;
    }
    saved.territories.add(Territory(0, wall, 8));
    saved.moves.add({'player': 1, 'vertex': 6});
    final key = GlobalKey();
    const palette = Palette(false);
    await tester.pumpWidget(
      MaterialApp(
        theme: palette.theme,
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.square(
              dimension: 200,
              child: GameBoard(Game.fromJson(saved.toJson())),
            ),
          ),
        ),
      ),
    );
    final render =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final dot = await tester.runAsync(() async {
      final image = await render.toImage();
      try {
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return rgba.getUint32((56 * image.width + 56) * 4);
      } finally {
        image.dispose();
      }
    });
    final red = palette.player(1).toARGB32();
    expect(dot, ((red & 0x00ffffff) << 8) | 0xff);
  });
}
