import 'package:dotwar/main.dart';
import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/match.dart';
import 'package:flutter/material.dart';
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
    await tester.tapAt(tester.getTopLeft(board) + const Offset(32, 32));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Передать ход'));
    await tester.tap(find.text('Передать ход'));
    await tester.pumpAndSettle();
    expect(find.text('Ходит Игрок 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
