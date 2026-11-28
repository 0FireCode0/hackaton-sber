import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/auth.dart';
import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmailClient extends DotWarClient {
  _EmailClient() : super.network(Uri.https('dotwar.example.test'));

  int _sent = 0;
  static const profile = {
    'name': 'Игрок',
    'email': 'player@example.test',
    'allowInvites': true,
  };

  @override
  Future<Json> call(String route, [Json data = const {}]) async {
    switch (route) {
      case '/register/start':
      case '/profile/email/start':
        return {'challengeId': 'challenge-${++_sent}'};
      case '/register/confirm':
      case '/profile/email/confirm':
        if (data['challengeId'] != 'challenge-$_sent' ||
            data['code'] != (_sent == 1 ? '123456' : '654321')) {
          throw const ApiError('Неверный код подтверждения');
        }
        return {
          'profile': {...profile, 'emailVerifiedAt': '2026-11-28T00:00:00Z'},
          if (route == '/register/confirm') 'recovery': 'TEST-RECOVERY-CODE',
        };
      default:
        throw StateError('Unexpected request: $route');
    }
  }
}

class _EmailSession extends Session {
  _EmailSession() {
    loading = false;
    client = _EmailClient();
  }

  @override
  Future<String?> authenticate(String route, Json data) async =>
      (await client.call(route, data))['recovery'] as String?;

  @override
  void dispose() {
    client.close();
    super.dispose();
  }
}

Finder field(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is TextField &&
      (widget.decoration?.hintText == label ||
          widget.decoration?.labelText == label),
);

void main() {
  testWidgets('registration shows recovery only after the current email code', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _EmailSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: AuthPage(session)));

    await tester.tap(find.text('Зарегистрироваться'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Логин'), 'player');
    await tester.enterText(field('Почта'), 'player@example.test');
    await tester.enterText(field('Пароль'), 'long-password');
    await tester.enterText(field('Повторите пароль'), 'long-password');
    await tester.ensureVisible(find.text('Получить код'));
    await tester.tap(find.text('Получить код'));
    await tester.pumpAndSettle();

    expect(find.text('Подтвердите почту'), findsOneWidget);
    expect(find.text('Код восстановления'), findsNothing);
    await tester.tap(find.text('Отправить ещё раз'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Код из письма'), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Подтвердить'));
    await tester.pumpAndSettle();
    expect(find.text('Неверный код подтверждения'), findsOneWidget);
    expect(find.text('Код восстановления'), findsNothing);

    await tester.enterText(field('Код из письма'), '654321');
    await tester.tap(find.widgetWithText(FilledButton, 'Подтвердить'));
    await tester.pumpAndSettle();
    expect(find.text('Подтвердите почту'), findsNothing);
    expect(find.text('Код восстановления'), findsOneWidget);
  });

  testWidgets('legacy profile shows verified status without leaving the form', (
    tester,
  ) async {
    final session = _EmailSession()..profile = {..._EmailClient.profile};
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: ProfileForm(session)));

    expect(find.text('Почта не подтверждена'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Подтвердить'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Код из письма'), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Подтвердить'));
    await tester.pumpAndSettle();

    expect(find.text('Подтвердите почту'), findsNothing);
    expect(find.text('Редактирование профиля'), findsOneWidget);
    expect(find.text('Почта подтверждена'), findsOneWidget);
  });
}
