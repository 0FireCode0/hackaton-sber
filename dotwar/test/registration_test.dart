import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/auth.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _RegistrationSession extends Session {
  @override
  Future<String?> authenticate(String route, Json data) async {
    if (route != '/register' ||
        data['login'] != 'player' ||
        data['email'] != 'player@example.test' ||
        data['password'] != 'long-password') {
      throw StateError('Unexpected registration request');
    }
    return 'TEST-RECOVERY-CODE';
  }
}

Finder field(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is TextField &&
      (widget.decoration?.hintText == label ||
          widget.decoration?.labelText == label),
);

void main() {
  testWidgets('registration shows the recovery code without an email step', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _RegistrationSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: AuthPage(session)));

    await tester.tap(find.text('Зарегистрироваться'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Логин'), 'player');
    await tester.enterText(field('Почта'), 'player@example.test');
    await tester.enterText(field('Пароль'), 'long-password');
    await tester.enterText(field('Повторите пароль'), 'long-password');
    final submit = find.widgetWithText(FilledButton, 'Зарегистрироваться');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Код из письма'), findsNothing);
    expect(find.text('Код восстановления'), findsOneWidget);
  });
}
