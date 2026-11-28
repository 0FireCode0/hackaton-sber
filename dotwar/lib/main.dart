import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';
import 'services/session.dart';
import 'ui/auth.dart';
import 'ui/design.dart';
import 'ui/home.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final platform = defaultTargetPlatform;

  final isMobile = !kIsWeb &&
      (platform == TargetPlatform.android ||
          platform == TargetPlatform.iOS);

  final isDesktop = !kIsWeb &&
      (platform == TargetPlatform.windows ||
          platform == TargetPlatform.macOS ||
          platform == TargetPlatform.linux);

  // Телефоны и планшеты
  if (isMobile) {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;

    final screenSize = view.physicalSize / view.devicePixelRatio;

    // 600 логических пикселей — граница планшета
    final isTablet = screenSize.shortestSide >= 600;

    await SystemChrome.setPreferredOrientations(
      isTablet
          ? const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]
          : const [
        DeviceOrientation.portraitUp,
      ],
    );
  }

  // ПК
  if (isDesktop) {
    await windowManager.ensureInitialized();

    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(1280, 720),
        center: true,
        title: 'DotWar',
      ),
          () async {
        // Минимальный размер окна
        await windowManager.setMinimumSize(
          const Size(960, 540),
        );

        // Фиксированное соотношение сторон 16:9
        await windowManager.setAspectRatio(16 / 9);

        await windowManager.show();
        await windowManager.focus();
      },
    );
  }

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
