import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'services/session.dart';
import 'ui/auth.dart';
import 'ui/design.dart';
import 'ui/home.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  runApp(DotWarApp(session));
  unawaited(session.initialize());
}

class DotWarApp extends StatelessWidget {
  const DotWarApp(this.session, {super.key});
  final Session session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (_, child) => MaterialApp(
      title: 'DotWar',
      debugShowCheckedModeBanner: false,
      theme: const Palette(false).theme,
      darkTheme: const Palette(true).theme,
      themeMode: session.dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: session.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: child!,
      ),
      home: session.loading
          ? const Scaffold(body: Center(child: Mark(size: 104)))
          : session.startupError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(session.startupError!),
                ),
              ),
            )
          : session.profile == null
          ? AuthPage(session)
          : session.label.isEmpty
          ? ProfileForm(session, setup: true)
          : HomePage(session),
    ),
  );
}
