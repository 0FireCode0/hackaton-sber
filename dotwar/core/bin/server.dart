import 'dart:io';

import 'package:dotwar_core/email.dart';
import 'package:dotwar_core/server.dart';

Future<void> main() async {
  final env = Platform.environment;
  final address = InternetAddress(env['DOTWAR_BIND'] ?? '127.0.0.1');
  final port = int.parse(env['DOTWAR_PORT'] ?? '8844');
  final sendEmailCode = emailCodeSender(env);
  if (sendEmailCode == null) {
    stderr.writeln('DotWar: email verification sender is not configured');
  }
  final server = DotWarServer(
    file: File(env['DOTWAR_STATE'] ?? 'state/dotwar.json'),
    sendEmailCode: sendEmailCode,
  );
  await server.load();
  await server.listen(address, port);
  stdout.writeln('DotWar listening at ${address.address}:${server.port}');
}
