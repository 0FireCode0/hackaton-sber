import 'package:dotwar/main.dart';
import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/auth.dart';
import 'package:dotwar/ui/design.dart';
import 'package:dotwar/ui/desktop.dart';
import 'package:dotwar/ui/match.dart';
import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _field(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

void _setScreen(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

_MemorySession _session(DotWarClient client, [Json? credentials]) {
  final session = _MemorySession()
    ..loading = false
    ..client = client;
  if (credentials != null) {
    client.token = credentials['token'] as String;
    session.profile = object(credentials['profile']);
  }
  addTearDown(client.close);
  addTearDown(session.dispose);
  return session;
}

Future<_MemorySession> _deviceSession() async {
  final server = DotWarServer();
  return _session(
    DotWarClient.local(server),
    await server.startDeviceSession('Игрок 1', null),
  );
}

void main() {
  testWidgets('recovery keeps its form and credentials across resize', (
    tester,
  ) async {
    _setScreen(tester, const Size(860, 600));
    final session = _session(DotWarClient.local(DotWarServer()));
    await tester.pumpWidget(DotWarApp(session));
    expect(find.byType(TerritoryBanner), findsOneWidget);

    final login = _field('Почта или логин');
    final code = _field('Код восстановления');
    await tester.enterText(login, 'player@example.test');
    await tester.tap(find.text('Забыли пароль?'));
    await tester.pumpAndSettle();
    await tester.enterText(code, 'RECOVERY');

    tester.view.physicalSize = const Size(390, 600);
    await tester.pumpAndSettle();
    expect(find.byType(TerritoryBanner), findsNothing);
    expect(find.text('Восстановление'), findsOneWidget);
    expect(tester.widget<TextField>(login).controller!.text, 'player@example.test');
    expect(tester.widget<TextField>(code).controller!.text, 'RECOVERY');
    expect(_field('Новый пароль'), findsOneWidget);
    expect(find.text('Код из письма'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile keeps account details and edits across resize', (
    tester,
  ) async {
    _setScreen(tester, const Size(1366, 768));
    const email = 'player@example.test';
    const avatar =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    final client = _InMemoryOnlineClient(DotWarServer());
    final credentials = await tester.runAsync(
      () => client.call('/register', {
        'login': 'player',
        'email': email,
        'password': 'long-password',
      }),
    );
    final session = _session(client, credentials!);
    await tester.pumpWidget(DotWarApp(session));
    expect(find.text('Настройка профиля'), findsOneWidget);
    expect(find.byType(TerritoryBanner), findsOneWidget);
    expect(find.text(email), findsOneWidget);

    await session.saveProfile('Игрок 1', avatar, true, bio: 'Старое описание');
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).push<void>(
      MaterialPageRoute(builder: (_) => ProfileForm(session)),
    );
    await tester.pumpAndSettle();

    final photo = find.byType(Avatar);
    final nickname = _field('Никнейм');
    final bio = _field('О себе');
    final invites = find.byType(Switch);
    expect(find.byType(DesktopEntry), findsOneWidget);
    expect(find.byType(TerritoryBanner), findsNothing);
    expect(tester.getSize(photo), const Size.square(104));
    expect(tester.widget<TextField>(bio).controller!.text, 'Старое описание');
    await tester.enterText(nickname, 'Новый ник');
    await tester.enterText(bio, 'б' * 161);
    expect(tester.widget<TextField>(bio).controller!.text.length, 160);
    const newBio = 'Играю по вечерам.';
    await tester.enterText(bio, newBio);
    await tester.tap(invites);
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(390, 480);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopEntry), findsNothing);
    expect(find.text(email), findsOneWidget);
    expect(find.byTooltip('Выбрать фото'), findsOneWidget);
    expect(tester.getSize(photo), const Size.square(94));
    expect(tester.widget<Avatar>(photo).value, avatar);
    expect(tester.widget<TextField>(nickname).controller!.text, 'Новый ник');
    expect(tester.widget<TextField>(bio).controller!.text, newBio);
    expect(tester.widget<Switch>(invites).value, isFalse);

    final save = find.widgetWithText(FilledButton, 'Сохранить');
    await tester.scrollUntilVisible(
      save,
      80,
      scrollable: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ).first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileForm), findsNothing);
    final profile = object((await client.call('/profile'))['profile']);
    expect(profile['name'], 'Новый ник');
    expect(profile['bio'], newBio);
    expect(profile['allowInvites'], isFalse);
    expect(profile['avatar'], avatar);
    expect(profile['email'], email);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home adapts its navigation and game modes to tablet rotation', (
    tester,
  ) async {
    final session = await _deviceSession();
    _setScreen(tester, const Size(390, 780));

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

    tester.view.physicalSize = const Size(600, 860);
    await tester.pumpAndSettle();
    final banner = find.byType(TerritoryBanner);
    final contacts = find.byTooltip('Контакты');
    expect(find.byType(GameDock), findsNothing);
    expect(find.text('Через интернет'), findsOneWidget);
    expect(
      tester.getBottomLeft(contacts).dy,
      lessThan(tester.getTopLeft(banner).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop sidebar keeps account actions at the bottom', (
    tester,
  ) async {
    final session = await _deviceSession();
    final token = session.client.token;
    _setScreen(tester, const Size(1366, 768));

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
    expect(session.client.token, token);
    expect(find.byType(TerritoryBanner), findsOneWidget);

    await tester.tap(logout);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выйти'));
    await tester.pumpAndSettle();
    expect(session.client.token, isNull);
    expect(find.byType(AuthPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop local match keeps its board and controls on resize', (
    tester,
  ) async {
    final session = await _deviceSession();
    _setScreen(tester, const Size(1366, 768));

    await tester.pumpWidget(DotWarApp(session));
    await tester.tap(find.text('На одном устройстве'));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopColumns), findsOneWidget);

    tester.view.physicalSize = const Size(600, 860);
    await tester.pumpAndSettle();
    final rules = find.text('Правила партии');
    final players = find.text('Игроки');
    expect(tester.getTopLeft(rules).dx, tester.getTopLeft(players).dx);
    expect(tester.getCenter(rules).dy, lessThan(tester.getCenter(players).dy));
    final start = find.text('Начать игру');
    await tester.ensureVisible(start);
    await tester.pump();
    await tester.tap(start);
    await tester.pumpAndSettle();

    final board = find.byType(GameBoard);
    final pass = find.text('Передать ход');
    final game = tester.widget<GameBoard>(board).game;
    expect(game.players, ['Игрок 1', 'Игрок 2']);
    expect(find.text('Счёт партии'), findsOneWidget);
    expect(tester.getBottomLeft(board).dy, lessThan(tester.getTopLeft(pass).dy));
    await tester.tap(board);
    await tester.pumpAndSettle();
    final vertex = game.placed;
    expect(vertex, isNotNull);
    expect(
      find.text('Можно перенести точку на другое свободное пересечение.'),
      findsOneWidget,
    );

    tester.view.physicalSize = const Size(860, 600);
    await tester.pumpAndSettle();
    expect(tester.getCenter(board).dx, lessThan(tester.getCenter(pass).dx));

    tester.view.physicalSize = const Size(390, 780);
    await tester.pumpAndSettle();
    expect(find.text('Счёт партии'), findsNothing);
    expect(tester.getCenter(board).dy, lessThan(tester.getCenter(pass).dy));
    expect(tester.widget<GameBoard>(board).game, same(game));
    expect(game.placed, vertex);
    await tester.tap(pass);
    await tester.pumpAndSettle();
    expect(game.active, 1);
    expect(game.placed, isNull);
    expect(game.colors[vertex!], 1);
    expect(find.text('Ходит Игрок 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _InMemoryOnlineClient extends DotWarClient {
  _InMemoryOnlineClient(this.server)
    : super.network(Uri.https('dotwar.example.test'));

  final DotWarServer server;

  @override
  Future<Json> call(String route, [Json data = const {}]) =>
      server.dispatch(route, data, token);
}

// Use the real transport routes without writing app settings during widget tests.
class _MemorySession extends Session {
  @override
  Future<void> logout() async {
    await client.call('/logout');
    client.token = null;
    profile = null;
    notifyListeners();
  }

  @override
  Future<void> saveProfile(
    String name,
    String avatar,
    bool allowInvites, {
    String? bio,
  }) async {
    final response = await client.call('/profile/save', {
      'name': name,
      'avatar': avatar,
      'allowInvites': allowInvites,
      'bio': ?bio,
    });
    profile = object(response['profile']);
    notifyListeners();
  }
}
