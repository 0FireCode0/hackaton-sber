import 'dart:async';

import 'package:dotwar/services/session.dart';
import 'package:dotwar/ui/home.dart';
import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('profile opens once and retries without losing cached data', (
    tester,
  ) async {
    final server = DotWarServer();
    final credentials = await server.startDeviceSession('Старое имя', null);
    final client = _ProfileTransport(server)
      ..token = credentials['token'] as String;
    final cached = object(credentials['profile']);
    final session = Session()
      ..loading = false
      ..client = client
      ..profile = cached;
    addTearDown(client.close);
    addTearDown(session.dispose);
    final saved = await client.call('/profile/save', {
      'name': 'Новое имя',
      'avatar': '',
      'allowInvites': true,
    });
    final initialRequest = Completer<void>();
    client.nextProfile = initialRequest;
    final app = MaterialApp(home: ProfilePage(session));

    await tester.pumpWidget(app);
    await tester.pumpWidget(app);
    expect(client.profileRequests, 1);
    expect(session.profile, same(cached));
    initialRequest.completeError(const ApiError('Сервер недоступен', 503));
    await tester.pumpAndSettle();
    expect(find.textContaining('Сервер недоступен'), findsOneWidget);
    expect(session.profile, same(cached));

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(client.profileRequests, 2);
    expect(session.profile?['name'], object(saved['profile'])['name']);
    expect(find.text('Повторить'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    final pending = Completer<void>();
    client.nextProfile = pending;
    await tester.pumpWidget(app);
    expect(client.profileRequests, 3);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.completeError(const ApiError('Сервер недоступен', 503));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _ProfileTransport extends DotWarClient {
  _ProfileTransport(DotWarServer server) : super.local(server);

  int profileRequests = 0;
  Completer<void>? nextProfile;

  @override
  Future<Json> call(String route, [Json data = const {}]) async {
    if (route == '/profile') {
      profileRequests++;
      final pending = nextProfile;
      nextProfile = null;
      if (pending != null) await pending.future;
    }
    return super.call(route, data);
  }
}
