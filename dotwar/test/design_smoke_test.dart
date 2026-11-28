import 'dart:async';
import 'dart:ui' as ui;

import 'package:dotwar/main.dart';
import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/design.dart';
import 'package:dotwar/ui/home.dart';
import 'package:dotwar/ui/lobby.dart';
import 'package:dotwar/ui/match.dart';
import 'package:dotwar/ui/turn_settings.dart';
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

class _InMemoryOnlineClient extends DotWarClient {
  _InMemoryOnlineClient(this.server, String token)
    : super.network(Uri.https('dotwar.example.test')) {
    this.token = token;
  }

  final DotWarServer server;

  @override
  Future<Json> call(String route, [Json data = const {}]) =>
      server.dispatch(route, data, token);
}

class _OnlineSession extends Session {
  @override
  Future<bool> connectOnline({bool interactive = false}) async => true;

  void useClient(DotWarClient next) {
    client = next;
    notifyListeners();
  }
}

class _DelayedProfileClient extends DotWarClient {
  _DelayedProfileClient() : super.local(DotWarServer());

  final response = Completer<Json>();

  @override
  Future<Json> call(String route, [Json data = const {}]) {
    expect(route, '/profile');
    return response.future;
  }
}

class _RecordingSession extends Session {
  _RecordingSession(this.server);
  final DotWarServer server;
  late Json lastRecord;

  @override
  Future<void> Function(Json) captureLocalGameRecorder() {
    final token = client.token;
    return (data) async {
      lastRecord = data;
      await server.dispatch('/history/local', data, token);
    };
  }
}

void main() {
  for (final change in ['token', 'account']) {
    test(
      'profile refresh ignores a stale response after $change changes',
      () async {
        final client = _DelayedProfileClient()..token = 'original';
        final session = Session()
          ..client = client
          ..profile = {'id': 'OWNER', 'name': 'Текущий'};
        addTearDown(client.close);
        addTearDown(session.dispose);
        final refresh = session.refreshProfile();
        if (change == 'token') {
          client.token = 'replacement';
        } else {
          session.profile = {'id': 'OTHER', 'name': 'Другой'};
        }
        final current = session.profile;
        client.response.complete({
          'profile': {'id': 'OWNER', 'name': 'Устаревший'},
        });
        await refresh;
        expect(session.profile, same(current));
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets(
      'login, registration, profile and modes at phone size, dark=$dark',
      (tester) async {
        setScreen(tester, const Size(390, 844));
        final client = DotWarClient.local(DotWarServer());
        addTearDown(client.close);
        final session = Session()
          ..loading = false
          ..client = client;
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

  testWidgets('a local match archives the first human seat and duration', (
    tester,
  ) async {
    setScreen(tester, const Size(1024, 768));
    final server = DotWarServer();
    final owner = await server.startDeviceSession('Рома', null);
    final client = DotWarClient.local(server)..token = owner['token'] as String;
    final session = _RecordingSession(server)
      ..client = client
      ..profile = object(owner['profile']);
    addTearDown(client.close);
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: LocalSetup(session)));
    await tester.tap(find.text('Начать игру'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Предложить завершить'));
    await tester.pumpAndSettle();
    final accept = find.text('Согласиться');
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(session.lastRecord['player'], 0);
    expect(session.lastRecord['duration'], isA<int>());
    expect(session.lastRecord['duration'], greaterThanOrEqualTo(0));
    expect(session.lastRecord['opponentId'], isNull);
    expect((await client.call('/history'))['history'], hasLength(1));
  });

  for (final (player, opponent, duration) in [
    (0, 'GUEST', null),
    (1, 'HOST', 37),
  ]) {
    testWidgets('LAN archives server metadata for seat $player', (tester) async {
      setScreen(tester, const Size(390, 844));
      final client = DotWarClient.local(DotWarServer(lanOnly: true));
      addTearDown(client.close);
      final game = Game(4, ['Хозяин', 'Гость'])
        ..proposeEnd(0)
        ..answerEnd(1, true);
      const finishedAt = '2026-11-28T12:00:00Z';
      Json? archive;
      await tester.pumpWidget(
        MaterialApp(
          home: MatchPage.network(
            {
              'id': 'ABC123',
              'archiveId': 'LAN-ARCHIVE',
              'player': player,
              'host': 'HOST',
              'guest': 'GUEST',
              'game': game.toJson(),
              'finishedAt': finishedAt,
              if (duration != null) 'duration': duration,
            },
            client,
            mode: 'Локальная сеть',
            record: (game, metadata) async {
              archive = {
                'id': metadata.id,
                'player': metadata.player,
                'opponentId': metadata.opponentId,
                'duration': metadata.duration,
                'time': metadata.time,
                'game': game.toJson(),
              };
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(archive, {
        'id': 'LAN-ARCHIVE',
        'player': player,
        'opponentId': opponent,
        'duration': duration,
        'time': finishedAt,
        'game': game.toJson(),
      });
    });
  }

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

  testWidgets('a timed turn discards a draft and passes to the next player', (
    tester,
  ) async {
    final game = Game(4, ['Первый', 'Второй'], turnSeconds: 30);
    await tester.pumpWidget(
      MaterialApp(home: MatchPage.local(game, mode: 'Матч', record: null)),
    );
    expect(find.text('30 сек.'), findsOneWidget);
    game.tap(0);
    game.bonusTurn = true;
    game.turnDeadline = DateTime.now().millisecondsSinceEpoch - 1;
    await tester.pump(const Duration(milliseconds: 200));
    expect(game.colors[0], 0);
    expect(game.bonusTurn, isFalse);
    expect(game.moves.single['action'], 'Пропуск по времени');
    expect(find.text('Ходит Второй'), findsOneWidget);
    expect(find.text('30 сек.'), findsOneWidget);
  });

  testWidgets('demo replay preserves moves and saves to its own account', (
    tester,
  ) async {
    setScreen(tester, const Size(360, 600));
    final server = DotWarServer();
    final owner = await server.startDeviceSession('Рома', null);
    final other = await server.startDeviceSession('Другой', null);
    final client = DotWarClient.local(server)..token = owner['token'] as String;
    final session = _RecordingSession(server)
      ..client = client
      ..profile = object(owner['profile']);
    await tester.pumpWidget(MaterialApp(home: LocalSetup(session)));
    await tester.tap(find.text('Демо'));
    await tester.pumpAndSettle();
    expect(find.text('Сложность бота 1'), findsOneWidget);
    expect(find.text('Сложность бота 2'), findsOneWidget);
    final turnTime = find.byType(TurnTimeField);
    await tester.ensureVisible(turnTime);
    await tester.pump();
    await tester.tap(turnTime);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 сек.').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Начать игру'));
    await tester.pump();
    await tester.tap(find.text('Начать игру'));
    await tester.pumpAndSettle();

    Game position() => tester.widget<GameBoard>(find.byType(GameBoard)).game;
    expect(find.text('5 сек.'), findsOneWidget);
    final first = position().moves.single['vertex'];
    expect(position().moves.single['player'], 0);
    await tester.tap(find.text('Ход назад'));
    await tester.pumpAndSettle();
    expect(position().moves, isEmpty);
    expect(position().colors.every((color) => color == 0), isTrue);
    await tester.tap(find.text('Ход вперёд'));
    await tester.pumpAndSettle();
    expect(position().moves.single['vertex'], first);

    await tester.tap(find.byType(DropdownButtonFormField<int>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Средний').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Настройки демо'));
    await tester.pumpAndSettle();
    expect(find.text('Скорость показа'), findsOneWidget);
    await tester.tap(find.text('Обычно · 1 сек.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Быстро · 0,4 сек.').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Автопоказ'));
    await tester.pump(const Duration(milliseconds: 399));
    expect(position().moves, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(position().moves.last['player'], 1);

    client.token = other['token'] as String;
    await tester.pageBack();
    await tester.pumpAndSettle();
    final history =
        (await server.dispatch(
              '/history',
              {},
              owner['token'] as String,
            ))['history']
            as List;
    expect(history.single['mode'], 'Демонстрация');
    expect(history.single['game']['turnSeconds'], 5);
    expect(history.single['game']['moves'], hasLength(2));
    expect(session.lastRecord.containsKey('player'), isFalse);
    expect(session.lastRecord['duration'], isA<int>());
    expect(session.lastRecord['opponentId'], isNull);
    expect((await client.call('/history'))['history'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('internet lobby restores the list and creates a timed room', (
    tester,
  ) async {
    final server = DotWarServer();
    final host = await server.startDeviceSession('Хозяин', null);
    await server.dispatch('/rooms/create', {'size': 4}, host['token'] as String);
    final player = await server.startDeviceSession('Игрок', null);
    final local = DotWarClient.local(server)..token = player['token'] as String;
    final online = _InMemoryOnlineClient(server, player['token'] as String);
    final session = _OnlineSession()
      ..loading = false
      ..profile = object(player['profile'])
      ..client = local;
    addTearDown(local.close);
    addTearDown(online.close);
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: LobbyPage(session, lan: false)));
    expect(find.text('Нет подключения к серверу'), findsOneWidget);

    session.useClient(online);
    await tester.pumpAndSettle();
    expect(find.text('Хозяин'), findsOneWidget);
    await tester.tap(find.byType(TurnTimeField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 сек.').last);
    await tester.pumpAndSettle();
    final create = find.widgetWithText(FilledButton, 'Создать комнату');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final roomList = await server.dispatch(
      '/rooms/list',
      {},
      host['token'] as String,
    );
    final room = (roomList['rooms'] as List).map(object).singleWhere(
      (room) => room['name'] == 'Игрок',
    );
    final joined = await server.dispatch('/rooms/join', {
      'room': room['id'],
    }, host['token'] as String);
    expect(object(joined['game'])['turnSeconds'], 15);
    await tester.pageBack();
    await tester.pumpAndSettle();

    session.useClient(local);
    await tester.pumpAndSettle();
    expect(find.text('Нет подключения к серверу'), findsOneWidget);
    expect(find.text('Хозяин'), findsNothing);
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
    await tester.tap(find.byTooltip('Добавить в друзья'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, 'ABCD1234');
    expect(find.text('ABCD1234'), findsOneWidget);
    await tester.tap(find.text('Найти по ID'));
    await tester.pumpAndSettle();
    expect(
      find.text('Для поиска друзей нужно подключение к интернету'),
      findsOneWidget,
    );
  });

  testWidgets('search sends a request that appears on the open Friends page', (
    tester,
  ) async {
    final server = DotWarServer();
    Future<Session> player(String name) async {
      final credentials = await server.startDeviceSession(name, null);
      return _OnlineSession()
        ..loading = false
        ..profile = object(credentials['profile'])
        ..client = _InMemoryOnlineClient(
          server,
          credentials['token'] as String,
        );
    }

    final sender = await player('Первый');
    final recipient = await player('Второй');
    Widget screen(Session session) =>
        MaterialApp(home: FriendsPage(session, key: ObjectKey(session)));

    await tester.pumpWidget(screen(sender));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Добавить в друзья'));
    await tester.pumpAndSettle();
    final id = (recipient.profile!['id'] as String).toLowerCase();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'ID: $id',
    );
    await tester.tap(find.text('Найти по ID'));
    await tester.pumpAndSettle();
    expect(find.text('Второй'), findsOneWidget);
    await tester.tap(find.text('Отправить запрос'));
    await tester.pumpAndSettle();
    expect(find.text('Запрос отправлен. Ожидает ответа.'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(screen(recipient));
    await tester.pumpAndSettle();
    expect(find.text('Запросы в друзья'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Отклонить'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Отклонить'));
    await tester.pumpAndSettle();
    expect((await recipient.client.call('/friends'))['pending'], isEmpty);
    expect(find.text('Запросы в друзья'), findsNothing);
    await sender.client.call('/friends/request', {'id': id});
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Запросы в друзья'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Принять'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Принять'));
    await tester.pumpAndSettle();
    expect(find.text('Запросы в друзья'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Первый');
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Первый',
      ),
      findsOneWidget,
    );
    expect((await sender.client.call('/friends'))['friends'], hasLength(1));
    expect(tester.takeException(), isNull);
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
