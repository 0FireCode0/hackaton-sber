import 'package:dotwar/main.dart';
import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/design.dart';
import 'package:dotwar/ui/desktop.dart';
import 'package:dotwar/ui/match.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home switches between the phone dock and desktop modes', (
    tester,
  ) async {
    final session = Session()
      ..loading = false
      ..profile = {'name': 'Игрок 1'};
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.view.physicalSize = const Size(390, 780);
    await tester.pumpWidget(DotWarApp(session));
    expect(find.byType(GameDock), findsOneWidget);
    expect(find.text('Режимы игры'), findsNothing);
    await tester.tap(find.text('Играть'));
    await tester.pumpAndSettle();
    expect(find.text('Выберите режим игры'), findsOneWidget);
    Navigator.of(tester.element(find.text('Выберите режим игры'))).pop();
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(860, 600);
    await tester.pumpAndSettle();
    expect(find.byType(GameDock), findsNothing);
    expect(find.byType(TerritoryBanner), findsOneWidget);
    expect(find.text('Режимы игры'), findsOneWidget);
    expect(find.text('Через интернет'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop sidebar keeps account actions at the bottom', (
    tester,
  ) async {
    final session = _LogoutSession()
      ..loading = false
      ..profile = {'name': 'Игрок 1'};
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpWidget(DotWarApp(session));

    final logout = find.text('Выйти из аккаунта');
    expect(tester.getCenter(logout).dx, lessThan(218));
    expect(tester.getCenter(logout).dy, greaterThan(700));
    expect(
      tester.getCenter(find.text('Профиль')).dy,
      lessThan(tester.getCenter(logout).dy),
    );

    tester.view.physicalSize = const Size(860, 320);
    await tester.pumpAndSettle();
    await tester.ensureVisible(logout);
    await tester.pumpAndSettle();
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(session.logoutCount, 0);
    expect(find.byType(TerritoryBanner), findsOneWidget);

    await tester.tap(logout);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выйти'));
    await tester.pumpAndSettle();
    expect(session.logoutCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop local match keeps its board and controls on resize', (
    tester,
  ) async {
    final session = Session()
      ..loading = false
      ..profile = {'name': 'Игрок 1'};
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpWidget(DotWarApp(session));
    await tester.tap(find.text('На одном устройстве'));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopColumns), findsOneWidget);
    await tester.tap(find.text('Начать игру'));
    await tester.pumpAndSettle();

    final board = find.byType(GameBoard);
    final pass = find.text('Передать ход');
    expect(tester.getCenter(board).dx, lessThan(tester.getCenter(pass).dx));
    await tester.tap(board);
    await tester.pumpAndSettle();
    expect(
      find.text('Можно перенести точку на другое свободное пересечение.'),
      findsOneWidget,
    );

    tester.view.physicalSize = const Size(390, 780);
    await tester.pumpAndSettle();
    expect(find.text('Счёт партии'), findsNothing);
    expect(tester.getCenter(board).dy, lessThan(tester.getCenter(pass).dy));
    await tester.tap(pass);
    await tester.pumpAndSettle();
    expect(find.text('Ходит Игрок 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _LogoutSession extends Session {
  int logoutCount = 0;

  @override
  Future<void> logout() async {
    logoutCount++;
  }
}
