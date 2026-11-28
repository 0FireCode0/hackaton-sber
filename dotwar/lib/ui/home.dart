import 'dart:async';

import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../services/session.dart';
import 'auth.dart';
import 'design.dart';
import 'desktop.dart';
import 'lobby.dart';
import 'match.dart';

const _gameModes = [
  (
    Icons.laptop_mac_rounded,
    'На одном устройстве',
    'Играйте вдвоём за одним экраном или с ботом.',
  ),
  (
    Icons.lan_outlined,
    'По локальной сети',
    'Создайте комнату и подключайтесь к ней из одной сети.',
  ),
  (
    Icons.language_rounded,
    'Через интернет',
    'Играйте с друзьями онлайн или сыграйте рейтинговую партию.',
  ),
];

class HomePage extends StatelessWidget {
  const HomePage(this.session, {super.key});

  final Session session;

  Future<void> _modes(BuildContext context) async {
    final mode = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Palette.of(context).bg,
      constraints: const BoxConstraints(maxWidth: 490),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => const ModesSheet(),
    );

    if (!context.mounted || mode == null) return;

    await _openMode(context, mode);
  }

  Future<void> _openMode(BuildContext context, int mode) async {
    await pushPage(context, switch (mode) {
      0 => LocalSetup(session),
      1 => LobbyPage(session, lan: true),
      _ => LobbyPage(session, lan: false),
    });
  }

  void _navigate(BuildContext context, int index) {
    switch (index) {
      case 0:
        pushPage(context, ProfilePage(session));
        break;

      case 1:
        pushPage(context, FriendsPage(session));
        break;

      case 2:
        _modes(context);
        break;

      case 3:
        pushPage(context, RankingPage(session));
        break;

      case 4:
        pushPage(context, SettingsPage(session));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isDesktopLayout(context)) {
      return _DesktopHome(
        session: session,
        navigate: (index) => _navigate(context, index),
        openMode: (mode) => _openMode(context, mode),
      );
    }
    final compact = MediaQuery.sizeOf(context).height < 700;

    return Scaffold(
      body: PageBody(
        top: 8,
        bottom: 0,
        children: [
          const Brand(),

          const Spacer(),

          Center(child: Mark(size: compact ? 73 : 96)),

          SizedBox(height: compact ? 23 : 44),

          title('Твой ход.\nТвоя территория.', fontSize: compact ? 27 : 30),

          const SizedBox(height: 12),

          muted(
            context,
            'Захватывайте территории\nи играйте с друзьями',
            center: true,
            size: 16,
          ),

          const Spacer(),
        ],
      ),

      bottomNavigationBar: GameDock(
        selected: 2,
        onChanged: (index) => _navigate(context, index),
      ),
    );
  }
}

class _DesktopHome extends StatelessWidget {
  const _DesktopHome({
    required this.session,
    required this.navigate,
    required this.openMode,
  });

  final Session session;
  final ValueChanged<int> navigate, openMode;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(width: 218, child: _sidebar(context)),
            VerticalDivider(width: 1, thickness: 1, color: p.line),
            Expanded(
              child: DesktopBody(
                maxWidth: 1190,
                child: desktopStack([
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Играть',
                          style: TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.7,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        tooltip: p.dark ? 'Светлая тема' : 'Тёмная тема',
                        onPressed: session.toggleTheme,
                        icon: Icon(
                          p.dark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const TerritoryBanner(),
                  const SizedBox(height: 23),
                  const Text(
                    'Режимы игры',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, mode) in _gameModes.indexed) ...[
                          if (index > 0) const SizedBox(width: 12),
                          Expanded(child: _modeCard(context, index, mode)),
                        ],
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidebar(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.dark ? const Color(0xff211f1f) : Colors.white,
      child: CustomScrollView(
        key: const PageStorageKey('desktop navigation'),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 23, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 7),
                    child: Brand(),
                  ),
                  const SizedBox(height: 24),
                  _destination(context, Icons.grid_view_rounded, 'Играть'),
                  const SizedBox(height: 4),
                  _destination(context, Icons.people_outline, 'Контакты', 1),
                  const SizedBox(height: 4),
                  _destination(
                    context,
                    Icons.emoji_events_outlined,
                    'Рейтинг',
                    3,
                  ),
                  const SizedBox(height: 4),
                  _destination(
                    context,
                    Icons.settings_outlined,
                    'Настройки',
                    4,
                  ),
                  const Spacer(),
                  const SizedBox(height: 16),
                  const Divider(height: 13),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: _navShape,
                    leading: Avatar(
                      value: session.profile?['avatar'] as String? ?? '',
                      size: 30,
                    ),
                    title: Text(
                      session.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text('Профиль'),
                    onTap: () => navigate(0),
                  ),
                  const SizedBox(height: 4),
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 11),
                    shape: _navShape,
                    minLeadingWidth: 20,
                    leading: const Icon(Icons.logout_rounded, size: 20),
                    iconColor: p.red,
                    textColor: p.red,
                    title: const Text(
                      'Выйти из аккаунта',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onTap: () => _confirmLogout(context, session),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static final _navShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(10),
  );

  Widget _destination(
    BuildContext context,
    IconData icon,
    String label, [
    int? index,
  ]) {
    final p = Palette.of(context);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 11),
      selected: index == null,
      selectedTileColor: p.red.withValues(alpha: .11),
      selectedColor: p.red,
      shape: _navShape,
      leading: Icon(icon, size: 20),
      minLeadingWidth: 20,
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      onTap: index == null ? null : () => navigate(index),
    );
  }

  Widget _modeCard(
    BuildContext context,
    int index,
    (IconData, String, String) mode,
  ) {
    final p = Palette.of(context);
    return Material(
      color: p.dark ? const Color(0xff222020) : const Color(0xfffffdfa),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openMode(index),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.red.withValues(alpha: .11),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Icon(mode.$1, color: p.red, size: 20),
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded, size: 18, color: p.red),
                ],
              ),
              const SizedBox(height: 11),
              Text(
                mode.$2,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 5),
              muted(context, mode.$3, size: 13),
            ],
          ),
        ),
      ),
    );
  }
}

class ModesSheet extends StatelessWidget {
  const ModesSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 43,
              height: 4,
              decoration: BoxDecoration(
                color: p.muted.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Выберите режим игры',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      letterSpacing: -.35,
                    ),
                  ),
                ),
                RoundAction(
                  Icons.close,
                  'Закрыть',
                  () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 25),
            for (final (i, mode) in _gameModes.indexed) ...[
              Panel(
                shadow: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 20,
                ),
                onTap: () => Navigator.pop(context, i),
                child: Row(
                  children: [
                    Container(
                      width: 65,
                      height: 65,
                      decoration: BoxDecoration(
                        color: p.tile,
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Icon(mode.$1, size: 32),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mode.$2,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 7),
                          muted(context, mode.$3, size: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (i < _gameModes.length - 1) const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmLogout(BuildContext context, Session session) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Выйти из аккаунта'),
      content: const Text('Вы уверены, что хотите выйти?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Отмена'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: Palette.of(ctx).red),
          child: const Text('Выйти'),
        ),
      ],
    ),
  );
  if (confirmed == true && context.mounted) {
    await session.logout();
    if (context.mounted) {
      Navigator.popUntil(context, (route) => route.isFirst);
    }
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage(this.session, {super.key});

  final Session session;

  static const _defaults = <String, bool>{
    'sound': true,
    'vibration': true,
    'confirmMove': false,
    'lastMove': true,
    'coordinates': false,
  };

  static final revision = ValueNotifier<int>(0);

  static SharedPreferences? _prefs;

  static final _initialization = init();

  static final _packageInfo = PackageInfo.fromPlatform();

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static bool get sound => _get('sound');
  static bool get vibration => _get('vibration');
  static bool get confirmMove => _get('confirmMove');
  static bool get lastMove => _get('lastMove');
  static bool get coordinates => _get('coordinates');

  static bool _get(String key) =>
      _prefs?.getBool('settings.$key') ??
          _defaults[key] ??
          false;

  Future<void> _set(
      BuildContext context,
      String key,
      bool value,
      ) async {
    try {
      await _initialization;

      if (!await _prefs!.setBool('settings.$key', value)) {
        throw StateError('Save failed');
      }

      revision.value++;
    } catch (_) {
      if (context.mounted) {
        toast(context, 'Не удалось сохранить настройку');
      }
    }
  }

  static Future<void> moveFeedback() async {
    await _initialization;

    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS;

    if (sound) {
      await SystemSound.play(SystemSoundType.click);
    }

    if (mobile && vibration) {
      await HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS;

    return ListenableBuilder(
      listenable: Listenable.merge([session, revision]),
      builder: (context, _) {
        final p = Palette.of(context);

        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            centerTitle: true,
            title: const Text(
              'Настройки',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          body: FutureBuilder<void>(
            future: _initialization,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Не удалось загрузить настройки'),
                );
              }

              if (snapshot.connectionState !=
                  ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              return SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final desktop =
                        constraints.maxWidth >= 850;

                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        desktop ? 32 : 16,
                        8,
                        desktop ? 32 : 16,
                        30,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 1000,
                          ),
                          child: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.stretch,
                            children: [
                              if (desktop)
                                Row(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _appearance(context),
                                    ),
                                    const SizedBox(width: 22),
                                    Expanded(
                                      child: _game(context),
                                    ),
                                  ],
                                )
                              else ...[
                                _appearance(context),
                                const SizedBox(height: 26),
                                _game(context),
                              ],

                              if (mobile) ...[
                                const SizedBox(height: 26),
                                _feedback(context),
                              ],

                              const SizedBox(height: 26),
                              _application(context),

                              const SizedBox(height: 26),
                              _management(context),

                              const SizedBox(height: 36),
                              _footer(context),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ──────────────────────────────────────────
  // ОФОРМЛЕНИЕ
  // ──────────────────────────────────────────

  Widget _appearance(BuildContext context) {
    return _section(context, 'Оформление', [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(child: _themePreview(context, false)),
            const SizedBox(width: 12),
            Expanded(child: _themePreview(context, true)),
          ],
        ),
      ),
    ]);
  }

  Widget _themePreview(BuildContext context, bool dark) {
    final p = Palette.of(context);
    final preview = Palette(dark);
    final selected = session.dark == dark;

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () {
          if (!selected) session.toggleTheme();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected
                ? p.red.withValues(alpha: .045)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected ? p.red : p.line,
              width: 1.4,
            ),
          ),
          child: Column(
            children: [
              Container(
                height: 115,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: preview.bg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: preview.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.grid_view_rounded,
                          size: 13,
                          color: preview.red,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'DotVar',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: preview.ink,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.settings_outlined,
                          size: 13,
                          color: preview.muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: 48,
                      height: 5,
                      decoration: BoxDecoration(
                        color: preview.ink,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: 65,
                      height: 4,
                      decoration: BoxDecoration(
                        color: preview.muted.withValues(alpha: .4),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      height: 25,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: preview.red,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'Играть',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        for (final icon in [
                          Icons.person_outline_rounded,
                          Icons.people_outline_rounded,
                          Icons.emoji_events_outlined,
                          Icons.settings_outlined,
                        ])
                          Expanded(
                            child: Icon(
                              icon,
                              size: 12,
                              color: preview.muted,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    dark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    size: 17,
                    color: selected ? p.red : p.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      dark ? 'Тёмная' : 'Светлая',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: selected ? p.red : p.line,
                  ),
                ],
              ),
              const SizedBox(height: 3),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────
  // ЗВУК И ВИБРАЦИЯ
  // ──────────────────────────────────────────

  Widget _feedback(BuildContext context) {
    return _section(context, 'Звук и вибрация', [
      _row(
        context,
        icon: Icons.volume_up_outlined,
        title: 'Звуковые эффекты',
        subtitle: 'Звуковое сопровождение игры',
        value: sound,
        onChanged: (value) async {
          await _set(context, 'sound', value);

          if (value && sound) {
            await SystemSound.play(SystemSoundType.click);
          }
        },
      ),
      _row(
        context,
        icon: Icons.vibration_rounded,
        title: 'Вибрация',
        subtitle: 'Тактильный отклик при постановке точки',
        value: vibration,
        onChanged: (value) async {
          await _set(context, 'vibration', value);

          if (value && vibration) {
            await HapticFeedback.selectionClick();
          }
        },
      ),
    ]);
  }

  // ──────────────────────────────────────────
  // ИГРОВОЙ ПРОЦЕСС
  // ──────────────────────────────────────────

  Widget _game(BuildContext context) {
    return _section(context, 'Игровой процесс', [
      _row(
        context,
        icon: Icons.touch_app_outlined,
        title: 'Подтверждение хода',
        subtitle: 'Защита от случайных нажатий',
        value: confirmMove,
        onChanged: (value) =>
            _set(context, 'confirmMove', value),
      ),
      _row(
        context,
        icon: Icons.my_location_rounded,
        title: 'Выделение последнего хода',
        subtitle: 'Отмечать последнюю поставленную точку',
        value: lastMove,
        onChanged: (value) =>
            _set(context, 'lastMove', value),
      ),
      _row(
        context,
        icon: Icons.grid_on_rounded,
        title: 'Координаты поля',
        subtitle: 'Нумерация строк и столбцов',
        value: coordinates,
        onChanged: (value) =>
            _set(context, 'coordinates', value),
      ),
    ]);
  }

  // ──────────────────────────────────────────
  // ПРИЛОЖЕНИЕ
  // ──────────────────────────────────────────

  Widget _application(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _packageInfo,
      builder: (context, snapshot) {
        final info = snapshot.data;

        final version = info == null
            ? '—'
            : '${info.version} (${info.buildNumber})';

        return _section(context, 'Приложение', [
          _row(
            context,
            icon: Icons.info_outline_rounded,
            title: 'О приложении',
            subtitle: 'Информация о DotVar',
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'DotVar',
              applicationVersion: version,
              applicationIcon: const Mark(size: 48),
              children: const [
                SizedBox(height: 16),
                Text(
                  'Стратегическая игра о захвате территорий. '
                      'Играйте с друзьями, побеждайте '
                      'и поднимайтесь в рейтинге.',
                ),
              ],
            ),
          ),
          _row(
            context,
            icon: Icons.description_outlined,
            title: 'Лицензии',
            subtitle: 'Стороннее программное обеспечение',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'DotVar',
              applicationVersion: version,
              applicationIcon: const Mark(size: 44),
            ),
          ),
          _row(
            context,
            icon: Icons.layers_outlined,
            title: 'Версия приложения',
            trailing: Text(
              version,
              style: TextStyle(
                color: Palette.of(context).muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ]);
      },
    );
  }

  // ──────────────────────────────────────────
  // УПРАВЛЕНИЕ
  // ──────────────────────────────────────────

  Widget _management(BuildContext context) {
    return _section(context, 'Управление', [
      _row(
        context,
        icon: Icons.restart_alt_rounded,
        title: 'Сбросить настройки',
        subtitle: 'Восстановить игровые настройки',
        onTap: () => _reset(context),
      ),
      _row(
        context,
        icon: Icons.logout_rounded,
        title: 'Выйти из аккаунта',
        subtitle: 'Завершить текущую сессию',
        destructive: true,
        onTap: () => _confirmLogout(context, session),
      ),
    ]);
  }

  Future<void> _reset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Сбросить настройки?'),
        content: const Text(
          'Игровые настройки будут возвращены '
              'к значениям по умолчанию. '
              'Аккаунт и история игр сохранятся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Palette.of(ctx).red,
            ),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await _initialization;

      for (final key in _defaults.keys) {
        if (!await _prefs!.remove('settings.$key')) {
          throw StateError('Reset failed');
        }
      }

      if (context.mounted) {
        toast(context, 'Настройки сброшены');
      }
    } catch (_) {
      if (context.mounted) {
        toast(context, 'Не удалось сбросить настройки');
      }
    } finally {
      revision.value++;
    }
  }

  // ──────────────────────────────────────────
  // КОНТЕЙНЕР СЕКЦИИ
  // ──────────────────────────────────────────

  Widget _section(
      BuildContext context,
      String title,
      List<Widget> children,
      ) {
    final p = Palette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 11),
          child: Text(
            title,
            style: TextStyle(
              color: p.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
            ),
          ),
        ),
        Material(
          color: Color.alphaBlend(
            p.ink.withValues(alpha: .025),
            p.bg,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(19),
            side: BorderSide(color: p.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: p.line,
                    indent: 66,
                    endIndent: 16,
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ──────────────────────────────────────────
  // УНИВЕРСАЛЬНАЯ СТРОКА НАСТРОЕК
  // ──────────────────────────────────────────

  Widget _row(
      BuildContext context, {
        required IconData icon,
        required String title,
        String? subtitle,
        bool? value,
        ValueChanged<bool>? onChanged,
        VoidCallback? onTap,
        Widget? trailing,
        bool destructive = false,
      }) {
    final p = Palette.of(context);
    final foreground = destructive ? p.red : p.ink;

    return InkWell(
      onTap: value != null && onChanged != null
          ? () => onChanged(!value)
          : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: destructive
                      ? p.red.withValues(alpha: .09)
                      : p.tile,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.15,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: p.muted,
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (value != null)
                Switch(
                  value: value,
                  onChanged: onChanged,
                  activeThumbColor: Colors.white,
                  activeTrackColor: p.red,
                  inactiveThumbColor: p.muted,
                  inactiveTrackColor: p.tile,
                  materialTapTargetSize:
                  MaterialTapTargetSize.shrinkWrap,
                )
              else if (trailing != null)
                trailing
              else if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: destructive ? p.red : p.muted,
                  ),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────
  // ПОДВАЛ
  // ──────────────────────────────────────────

  Widget _footer(BuildContext context) {
    final p = Palette.of(context);

    return Center(
      child: Column(
        children: [
          const Mark(size: 32),
          const SizedBox(height: 12),
          Text(
            'DotVar',
            style: TextStyle(
              color: p.ink,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Твой ход. Твоя территория.',
            style: TextStyle(
              color: p.muted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          FutureBuilder<PackageInfo>(
            future: _packageInfo,
            builder: (context, snapshot) {
              return Text(
                snapshot.hasData
                    ? 'Версия ${snapshot.data!.version}'
                    : '',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 11,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}


class ProfilePage extends StatelessWidget {
  const ProfilePage(this.session, {super.key});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final p = Palette.of(context);
        final profile = session.profile ?? {};

        final id = profile['id']?.toString() ?? '—';
        final rank = profile['rank']?.toString() ?? '—';
        final mmr = profile['mmr']?.toString() ?? '—';
        final place = profile['place']?.toString();

        final wins = _toInt(profile['wins']);
        final losses = _toInt(profile['losses']);
        final draws = _toInt(profile['draws']);

        final totalGames = _toInt(profile['gamesPlayed']) ??
            ((wins != null || losses != null || draws != null)
                ? (wins ?? 0) + (losses ?? 0) + (draws ?? 0)
                : null);

        final winRate = _toDouble(profile['winRate']) ??
            (wins != null && totalGames != null && totalGames > 0
                ? wins / totalGames * 100
                : null);

        final currentStreak = _toInt(profile['currentStreak']);
        final bestStreak = _toInt(profile['bestStreak']);
        final friendsCount = _toInt(profile['friendsCount']);

        final progressRaw = _toDouble(profile['rankProgress']);
        final rankProgress = progressRaw == null
            ? null
            : (progressRaw > 1 ? progressRaw / 100 : progressRaw)
            .clamp(0.0, 1.0)
            .toDouble();

        final mmrHistory = _toDoubleList(profile['mmrHistory']);
        final recentMatches = _toMapList(profile['recentMatches']);

        final modes = profile['gamesByMode'] is Map
            ? profile['gamesByMode'] as Map
            : const <dynamic, dynamic>{};

        final singleGames = _toInt(modes['single']) ??
            _toInt(profile['singleGames']);
        final lanGames = _toInt(modes['lan']) ??
            _toInt(profile['lanGames']);
        final onlineGames = _toInt(modes['online']) ??
            _toInt(profile['onlineGames']);

        final registered =
            profile['createdAt'] ?? profile['registeredAt'];

        final desktop = isDesktopLayout(context);

        final metrics = [
          _Metric(
            'Всего партий',
            totalGames?.toString() ?? '—',
            Icons.grid_view_rounded,
            p.ink,
            'Сыграно матчей',
          ),
          _Metric(
            'Победы',
            wins?.toString() ?? '—',
            Icons.emoji_events_rounded,
            const Color(0xff299b69),
            'Успешные партии',
          ),
          _Metric(
            'Поражения',
            losses?.toString() ?? '—',
            Icons.close_rounded,
            p.red,
            'Проигранные матчи',
          ),
          _Metric(
            'Процент побед',
            winRate == null
                ? '—'
                : '${winRate.toStringAsFixed(1)}%',
            Icons.trending_up_rounded,
            const Color(0xff299b69),
            'От общего числа партий',
          ),
          _Metric(
            'Серия побед',
            currentStreak?.toString() ?? '—',
            Icons.local_fire_department_rounded,
            const Color(0xffe39b37),
            'Подряд сейчас',
          ),
          _Metric(
            'Рекорд серии',
            bestStreak?.toString() ?? '—',
            Icons.bolt_rounded,
            const Color(0xffa47bd4),
            'Лучшая серия побед',
          ),
        ];

        Widget section(
            String title,
            String subtitle,
            Widget child, {
              Widget? trailing,
            }) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionTitle(
                context,
                title,
                subtitle,
                trailing: trailing,
              ),
              const SizedBox(height: 14),
              child,
            ],
          );
        }

        Widget gap() => const SizedBox(height: 26);

        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            backgroundColor: p.bg,
            foregroundColor: p.ink,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            centerTitle: true,
            title: const Text(
              'Профиль',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: IconButton(
                  tooltip: 'Редактировать профиль',
                  onPressed: () => pushPage(
                    context,
                    ProfileForm(session),
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: p.tile,
                    foregroundColor: p.ink,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                desktop ? 30 : 16,
                12,
                desktop ? 30 : 16,
                40,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 1180,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _hero(context, profile, id),

                      gap(),

                      if (desktop) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: section(
                                'Игровая статистика',
                                'Твои результаты на поле',
                                _statisticsGrid(context, metrics),
                              ),
                            ),
                            const SizedBox(width: 22),
                            Expanded(
                              flex: 5,
                              child: section(
                                'Рейтинг',
                                'Твоя позиция среди игроков',
                                _ratingSection(
                                  context,
                                  rank: rank,
                                  mmr: mmr,
                                  place: place,
                                  progress: rankProgress,
                                  nextRank:
                                  profile['nextRank']?.toString(),
                                  history: mmrHistory,
                                ),
                              ),
                            ),
                          ],
                        ),

                        gap(),

                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: section(
                                'Последние матчи',
                                'Твои недавние сражения',
                                _recentMatches(
                                  context,
                                  recentMatches,
                                ),
                              ),
                            ),
                            const SizedBox(width: 22),
                            Expanded(
                              flex: 5,
                              child: section(
                                'Достижения',
                                'Награды за твои успехи',
                                _achievements(
                                  context,
                                  totalGames ?? 0,
                                  wins ?? 0,
                                  currentStreak ?? 0,
                                  bestStreak ?? 0,
                                ),
                              ),
                            ),
                          ],
                        ),

                        gap(),

                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: section(
                                'Игровая активность',
                                'Предпочитаемые режимы',
                                _modeStatistics(
                                  context,
                                  singleGames,
                                  lanGames,
                                  onlineGames,
                                ),
                              ),
                            ),
                            const SizedBox(width: 22),
                            Expanded(
                              flex: 5,
                              child: section(
                                'Сообщество',
                                'Твой профиль в DotWar',
                                _socialSection(
                                  context,
                                  friendsCount,
                                  registered,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        section(
                          'Игровая статистика',
                          'Твои результаты и достижения на поле',
                          _statisticsGrid(context, metrics),
                        ),

                        gap(),

                        section(
                          'Соревновательный рейтинг',
                          'Твоя позиция среди остальных игроков',
                          _ratingSection(
                            context,
                            rank: rank,
                            mmr: mmr,
                            place: place,
                            progress: rankProgress,
                            nextRank:
                            profile['nextRank']?.toString(),
                            history: mmrHistory,
                          ),
                        ),

                        gap(),

                        section(
                          'Последние матчи',
                          'Результаты твоих недавних сражений',
                          _recentMatches(
                            context,
                            recentMatches,
                          ),
                        ),

                        gap(),

                        section(
                          'Достижения',
                          'Награды за твои успехи в DotWar',
                          _achievements(
                            context,
                            totalGames ?? 0,
                            wins ?? 0,
                            currentStreak ?? 0,
                            bestStreak ?? 0,
                          ),
                        ),

                        gap(),

                        section(
                          'Игровая активность',
                          'В каких режимах ты предпочитаешь играть',
                          _modeStatistics(
                            context,
                            singleGames,
                            lanGames,
                            onlineGames,
                          ),
                        ),

                        gap(),

                        section(
                          'Сообщество',
                          'Твой профиль в DotWar',
                          _socialSection(
                            context,
                            friendsCount,
                            registered,
                          ),
                        ),
                      ],

                      const SizedBox(height: 28),
                      _historyButton(context),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // ОСНОВНАЯ КАРТОЧКА ИГРОКА
  // ============================================================


  Widget _hero(BuildContext context, Map profile, String id) {
    final p = Palette.of(context);

    final rank = profile['rank']?.toString() ?? '—';
    final mmr = profile['mmr']?.toString() ?? '—';
    final place = profile['place']?.toString();
    final online = profile['online'] == true;
    final bio = profile['bio']?.toString().trim() ?? '';
    final registered = profile['createdAt'] ?? profile['registeredAt'];

    Future<void> copyId() async {
      if (id == '—') return;

      await Clipboard.setData(ClipboardData(text: id));

      if (context.mounted) {
        toast(context, 'ID скопирован');
      }
    }

    Widget badge(IconData icon, String text, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 7),
            Text(
              text,
              style: TextStyle(
                color: p.ink,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    Widget infoChip(
        IconData icon,
        String label,
        String value, {
          VoidCallback? onTap,
          bool copy = false,
        }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Ink(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: p.bg.withValues(alpha: .75),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: p.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: p.muted),
                const SizedBox(width: 9),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      value,
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (copy) ...[
                  const SizedBox(width: 9),
                  Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: p.red,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    Widget identity({required bool wide}) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.red.withValues(alpha: .08),
              border: Border.all(
                color: p.red.withValues(alpha: .3),
                width: 1.5,
              ),
            ),
            child: Avatar(
              value: profile['avatar']?.toString() ?? '',
              size: wide ? 82 : 70,
            ),
          ),

          const SizedBox(width: 16),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: wide ? 25 : 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.8,
                  ),
                ),

                const SizedBox(height: 7),

                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: online
                            ? const Color(0xff35b779)
                            : p.muted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      online ? 'В сети' : 'Не в сети',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    badge(
                      Icons.military_tech_rounded,
                      rank == '—' ? 'Без ранга' : rank,
                      p.red,
                    ),
                    badge(
                      Icons.insights_rounded,
                      '$mmr MMR',
                      p.ink,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }

    final details = Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        infoChip(
          Icons.fingerprint_rounded,
          'ID игрока',
          id,
          onTap: id == '—' ? null : copyId,
          copy: true,
        ),
        infoChip(
          Icons.emoji_events_outlined,
          'Место в рейтинге',
          place == null ? 'Не определено' : '#$place',
        ),
        infoChip(
          Icons.calendar_today_outlined,
          'Регистрация',
          registered == null
              ? 'Не указана'
              : _formatDate(registered),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 850;

        return Container(
          padding: EdgeInsets.all(wide ? 24 : 17),
          decoration: BoxDecoration(
            color: p.dark
                ? p.tile.withValues(alpha: .55)
                : const Color(0xfffffdfb),
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: p.line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: p.dark ? 0 : .025,
                ),
                blurRadius: 20,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: identity(wide: true),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 5,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: details,
                      ),
                    ),
                  ],
                )
              else ...[
                identity(wide: false),
                const SizedBox(height: 17),
                details,
              ],

              if (bio.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: p.bg.withValues(alpha: .75),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    bio,
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }


  Widget _tag(
      BuildContext context,
      IconData icon,
      String text,
      Color color,
      ) {
    final p = Palette.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: p.ink,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroInfo(
      BuildContext context,
      IconData icon,
      String label,
      String value,
      ) {
    final p = Palette.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: p.muted),
        const SizedBox(width: 7),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: p.muted,
                fontSize: 10,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                color: p.ink,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // ЗАГОЛОВКИ РАЗДЕЛОВ
  // ============================================================

  Widget _sectionTitle(
      BuildContext context,
      String title,
      String subtitle, {
        Widget? trailing,
      }) {
    final p = Palette.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 4,
          height: 34,
          decoration: BoxDecoration(
            color: p.red,
            borderRadius: BorderRadius.circular(5),
          ),
        ),

        const SizedBox(width: 11),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: p.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: p.muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),

        if (trailing != null) trailing,
      ],
    );
  }

  // ============================================================
  // ИГРОВАЯ СТАТИСТИКА
  // ============================================================

  Widget _statisticsGrid(
      BuildContext context,
      List<_Metric> metrics,
      ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 750 ? 3 : 2;
        final gap = 12.0;

        final width =
            (constraints.maxWidth - gap * (columns - 1)) /
                columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: metrics.map((metric) {
            return SizedBox(
              width: width,
              child: _metricCard(context, metric),
            );
          }).toList(),
        );
      },
    );
  }


  Widget _metricCard(BuildContext context, _Metric metric) {
    final p = Palette.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.dark
            ? p.tile.withValues(alpha: .4)
            : const Color(0xfffffdf9),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: metric.color.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  metric.icon,
                  color: metric.color,
                  size: 19,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.arrow_outward_rounded,
                size: 15,
                color: p.muted.withValues(alpha: .55),
              ),
            ],
          ),

          const SizedBox(height: 17),

          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              metric.value,
              style: TextStyle(
                color: p.ink,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            metric.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.ink,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 4),

          Text(
            metric.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.muted,
              fontSize: 10,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }


  // ============================================================
  // РЕЙТИНГ И MMR
  // ============================================================

  Widget _ratingSection(
      BuildContext context, {
        required String rank,
        required String mmr,
        required String? place,
        required double? progress,
        required String? nextRank,
        required List<double> history,
      }) {
    final p = Palette.of(context);

    return _panel(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: p.red.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.emoji_events_rounded,
                  color: p.red,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Текущий рейтинг',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Соревновательная система DotWar',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 20) / 3;

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: width,
                    child: _ratingMetric(
                      context,
                      'Ранг',
                      rank,
                      Icons.military_tech_rounded,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _ratingMetric(
                      context,
                      'MMR',
                      mmr,
                      Icons.insights_rounded,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _ratingMetric(
                      context,
                      'Место',
                      place == null ? '—' : '#$place',
                      Icons.leaderboard_rounded,
                    ),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 22),

          Divider(color: p.line, height: 1),

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: Text(
                  'Прогресс ранга',
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (progress != null)
                Text(
                  '${(progress * 100).round()}%',
                  style: TextStyle(
                    color: p.red,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),

          const SizedBox(height: 11),

          if (progress != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 9,
                backgroundColor: p.line,
                valueColor: AlwaysStoppedAnimation(p.red),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              nextRank == null
                  ? 'Следующий этап развития ранга'
                  : 'Следующий ранг: $nextRank',
              style: TextStyle(
                color: p.muted,
                fontSize: 11,
              ),
            ),
          ] else
            Text(
              'Прогресс появится после подключения данных ранговой системы.',
              style: TextStyle(
                color: p.muted,
                fontSize: 12,
              ),
            ),

          const SizedBox(height: 24),

          Text(
            'История рейтинга',
            style: TextStyle(
              color: p.ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 14),

          if (history.length >= 2) ...[
            SizedBox(
              height: 145,
              width: double.infinity,
              child: CustomPaint(
                painter: _MmrChartPainter(
                  values: history,
                  lineColor: p.red,
                  gridColor: p.line,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Начало',
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 10,
                  ),
                ),
                Text(
                  'Последний матч',
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ] else
            Container(
              height: 110,
              width: double.infinity,
              decoration: BoxDecoration(
                color: p.bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.show_chart_rounded,
                    size: 30,
                    color: p.muted,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Недостаточно данных для графика',
                    style: TextStyle(
                      color: p.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Сыграй несколько рейтинговых матчей',
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _ratingMetric(
      BuildContext context,
      String label,
      String value,
      IconData icon,
      ) {
    final p = Palette.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: p.red),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: p.ink,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              color: p.muted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ПОСЛЕДНИЕ МАТЧИ
  // ============================================================

  Widget _recentMatches(
      BuildContext context,
      List<Map<String, dynamic>> matches,
      ) {
    final p = Palette.of(context);

    if (matches.isEmpty) {
      return _panel(
        context,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 25),
          child: Column(
            children: [
              Icon(
                Icons.sports_esports_outlined,
                size: 37,
                color: p.muted,
              ),
              const SizedBox(height: 12),
              Text(
                'Матчей пока нет',
                style: TextStyle(
                  color: p.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Здесь появится история твоих сражений',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final visible = matches.take(5).toList();

    return _panel(
      context,
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        children: List.generate(visible.length, (index) {
          final match = visible[index];

          final result =
          (match['result'] ?? match['status'] ?? '')
              .toString()
              .toLowerCase();

          final won = [
            'win',
            'won',
            'victory',
            'победа',
            'выиграл',
          ].contains(result);

          final lost = [
            'loss',
            'lost',
            'defeat',
            'поражение',
            'проиграл',
          ].contains(result);

          final draw = [
            'draw',
            'ничья',
          ].contains(result);

          final color = won
              ? const Color(0xff299b69)
              : lost
              ? p.red
              : const Color(0xffd69b39);

          final resultLabel = won
              ? 'Победа'
              : lost
              ? 'Поражение'
              : draw
              ? 'Ничья'
              : 'Завершён';

          final opponent = match['opponent'] ??
              match['opponentName'] ??
              'Соперник';

          final mode = match['mode'] ?? 'Режим не указан';

          final date = _formatDate(
            match['date'] ?? match['playedAt'],
          );

          final change = _formatMmrChange(
            match['mmrChange'],
          );

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        won
                            ? Icons.emoji_events_rounded
                            : lost
                            ? Icons.close_rounded
                            : Icons.handshake_outlined,
                        color: color,
                        size: 21,
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            opponent.toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '$mode · $date',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.muted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 8),

                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          resultLabel,
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (change.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            change,
                            style: TextStyle(
                              color: p.muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              if (index != visible.length - 1)
                Divider(
                  color: p.line,
                  height: 1,
                  indent: 15,
                  endIndent: 15,
                ),
            ],
          );
        }),
      ),
    );
  }

  // ============================================================
  // ДОСТИЖЕНИЯ
  // ============================================================

  Widget _achievements(
      BuildContext context,
      int games,
      int wins,
      int currentStreak,
      int bestStreak,
      ) {
    final achievements = [
      _Achievement(
        'Первый шаг',
        'Сыграй свою первую партию',
        Icons.flag_rounded,
        games,
        1,
      ),
      _Achievement(
        'Первая победа',
        'Одержи первую победу',
        Icons.emoji_events_rounded,
        wins,
        1,
      ),
      _Achievement(
        'Тактик',
        'Сыграй 10 партий',
        Icons.psychology_rounded,
        games,
        10,
      ),
      _Achievement(
        'Победитель',
        'Одержи 10 побед',
        Icons.military_tech_rounded,
        wins,
        10,
      ),
      _Achievement(
        'Ветеран',
        'Сыграй 50 партий',
        Icons.workspace_premium_rounded,
        games,
        50,
      ),
      _Achievement(
        'Несокрушимый',
        'Выиграй 5 матчей подряд',
        Icons.local_fire_department_rounded,
        bestStreak,
        5,
      ),
      _Achievement(
        'Легенда поля',
        'Одержи 100 побед',
        Icons.stars_rounded,
        wins,
        100,
      ),
      _Achievement(
        'В огне',
        'Поддерживай серию из 3 побед',
        Icons.bolt_rounded,
        currentStreak,
        3,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 750 ? 4 : 2;
        final gap = 10.0;
        final width =
            (constraints.maxWidth - gap * (columns - 1)) /
                columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: achievements.map((achievement) {
            return SizedBox(
              width: width,
              child: _achievementCard(
                context,
                achievement,
              ),
            );
          }).toList(),
        );
      },
    );
  }


  Widget _achievementCard(
      BuildContext context,
      _Achievement achievement,
      ) {
    final p = Palette.of(context);

    final progress = achievement.target <= 0
        ? 0.0
        : (achievement.current / achievement.target)
        .clamp(0.0, 1.0)
        .toDouble();

    final unlocked =
        achievement.current >= achievement.target;

    final color = unlocked
        ? const Color(0xff299b69)
        : p.red;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.dark
            ? p.tile.withValues(alpha: .4)
            : const Color(0xfffffdf9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: unlocked
              ? color.withValues(alpha: .35)
              : p.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  achievement.icon,
                  color: color,
                  size: 21,
                ),
              ),

              const Spacer(),

              Icon(
                unlocked
                    ? Icons.check_circle_rounded
                    : Icons.lock_outline_rounded,
                color: unlocked ? color : p.muted,
                size: 18,
              ),
            ],
          ),

          const SizedBox(height: 14),

          Text(
            achievement.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.ink,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            achievement.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.muted,
              fontSize: 10,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 14),

          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: p.line,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),

          const SizedBox(height: 8),

          Text(
            unlocked
                ? 'Получено'
                : '${achievement.current} / ${achievement.target}',
            style: TextStyle(
              color: unlocked ? color : p.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }


  // ============================================================
  // СТАТИСТИКА ПО РЕЖИМАМ
  // ============================================================


  Widget _modeStatistics(
      BuildContext context,
      int? single,
      int? lan,
      int? online,
      ) {
    final p = Palette.of(context);

    final modes = [
      _Metric(
        'На одном устройстве',
        single?.toString() ?? '—',
        Icons.person_rounded,
        const Color(0xff5794d6),
        'Одиночные партии',
      ),
      _Metric(
        'Локальная сеть',
        lan?.toString() ?? '—',
        Icons.wifi_rounded,
        const Color(0xff299b69),
        'Игра по локальной сети',
      ),
      _Metric(
        'Онлайн',
        online?.toString() ?? '—',
        Icons.public_rounded,
        const Color(0xffa47bd4),
        'Игра через интернет',
      ),
    ];

    final values = [single, lan, online];
    final known = values.any((value) => value != null);
    final total = values.fold<int>(
      0,
          (sum, value) => sum + (value ?? 0),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 650
            ? 3
            : constraints.maxWidth >= 420
            ? 2
            : 1;

        const gap = 10.0;

        final width =
            (constraints.maxWidth - gap * (columns - 1)) /
                columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: List.generate(modes.length, (index) {
            final mode = modes[index];
            final value = values[index];

            final fraction = known && total > 0
                ? ((value ?? 0) / total).clamp(0.0, 1.0)
                : 0.0;

            return SizedBox(
              width: width,
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: p.dark
                      ? p.tile.withValues(alpha: .4)
                      : const Color(0xfffffdf9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: mode.color.withValues(alpha: .11),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            mode.icon,
                            color: mode.color,
                            size: 20,
                          ),
                        ),

                        const Spacer(),

                        Text(
                          mode.value,
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 13),

                    Text(
                      mode.title,
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      mode.description,
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 10,
                      ),
                    ),

                    const SizedBox(height: 13),

                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 5,
                        backgroundColor: p.line,
                        valueColor: AlwaysStoppedAnimation(
                          mode.color,
                        ),
                      ),
                    ),

                    const SizedBox(height: 7),

                    Text(
                      known
                          ? '${(fraction * 100).round()}% партий'
                          : 'Нет данных',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        );
      },
    );
  }


  // ============================================================
  // ИСТОРИЯ ИГР
  // ============================================================

  Widget _historyButton(BuildContext context) {
    final p = Palette.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => pushPage(
          context,
          HistoryPage(session),
        ),
        borderRadius: BorderRadius.circular(19),
        child: Ink(
          padding: const EdgeInsets.all(19),
          decoration: BoxDecoration(
            color: p.dark
                ? p.tile.withValues(alpha: .4)
                : const Color(0xfffffdf9),
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: p.line),
          ),
          child: Row(
            children: [
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: p.red.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.history_rounded,
                  color: p.red,
                  size: 25,
                ),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Полная история игр',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Все матчи, соперники и результаты',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              Icon(
                Icons.arrow_forward_ios_rounded,
                color: p.muted,
                size: 17,
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _socialSection(
      BuildContext context,
      int? friendsCount,
      dynamic registered,
      ) {
    final p = Palette.of(context);

    return _panel(
      context,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: p.red.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.people_alt_outlined,
                  color: p.red,
                  size: 22,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Друзья',
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Твои контакты в DotWar',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              Text(
                friendsCount?.toString() ?? '—',
                style: TextStyle(
                  color: p.ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),

          const SizedBox(height: 17),

          Divider(height: 1, color: p.line),

          const SizedBox(height: 16),

          Row(
            children: [
              Icon(
                Icons.calendar_month_outlined,
                color: p.muted,
                size: 20,
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Text(
                  'Дата регистрации',
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              Text(
                _formatDate(registered),
                style: TextStyle(
                  color: p.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }


  // ============================================================
  // ОБЩИЕ КОМПОНЕНТЫ
  // ============================================================

  Widget _panel(
      BuildContext context, {
        required Widget child,
        EdgeInsets padding = const EdgeInsets.all(18),
      }) {
    final p = Palette.of(context);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: p.dark
            ? p.tile.withValues(alpha: .4)
            : const Color(0xfffffdf9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line),
      ),
      child: child,
    );
  }

  // ============================================================
  // ПРЕОБРАЗОВАНИЕ ДАННЫХ
  // ============================================================

  int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();

    return double.tryParse(value.toString())?.toInt();
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();

    return double.tryParse(value.toString());
  }

  List<double> _toDoubleList(dynamic value) {
    if (value is! List) return [];

    final result = <double>[];

    for (final item in value) {
      if (item is Map) {
        final number = _toDouble(
          item['mmr'] ?? item['value'],
        );

        if (number != null) result.add(number);
      } else {
        final number = _toDouble(item);

        if (number != null) result.add(number);
      }
    }

    return result;
  }

  List<Map<String, dynamic>> _toMapList(dynamic value) {
    if (value is! List) return [];

    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  String _formatDate(dynamic value) {
    if (value == null) return '—';

    DateTime? date;

    if (value is DateTime) {
      date = value;
    } else {
      date = DateTime.tryParse(value.toString());
    }

    if (date == null) return value.toString();

    final d = date.toLocal();

    return '${d.day.toString().padLeft(2, '0')}.'
        '${d.month.toString().padLeft(2, '0')}.'
        '${d.year}';
  }

  String _formatMmrChange(dynamic value) {
    if (value == null) return '';

    final number = _toDouble(value);

    if (number == null) return value.toString();

    final formatted = number % 1 == 0
        ? number.toInt().toString()
        : number.toStringAsFixed(1);

    return '${number > 0 ? '+' : ''}$formatted MMR';
  }
}

// ============================================================
// МОДЕЛИ ДАННЫХ ДЛЯ ПРОФИЛЯ
// ============================================================

class _Metric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String description;

  const _Metric(
      this.title,
      this.value,
      this.icon,
      this.color,
      this.description,
      );
}

class _Achievement {
  final String title;
  final String description;
  final IconData icon;
  final int current;
  final int target;

  const _Achievement(
      this.title,
      this.description,
      this.icon,
      this.current,
      this.target,
      );
}

// ============================================================
// ГРАФИК ИЗМЕНЕНИЯ MMR
// ============================================================

class _MmrChartPainter extends CustomPainter {
  final List<double> values;
  final Color lineColor;
  final Color gridColor;

  _MmrChartPainter({
    required this.values,
    required this.lineColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (int i = 0; i <= 3; i++) {
      final y = size.height * i / 3;

      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        gridPaint,
      );
    }

    double minValue = values.reduce(
          (a, b) => a < b ? a : b,
    );

    double maxValue = values.reduce(
          (a, b) => a > b ? a : b,
    );

    if (minValue == maxValue) {
      maxValue = minValue + 1;
    }

    final range = maxValue - minValue;
    final points = <Offset>[];

    for (int i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);

      final normalized =
          (values[i] - minValue) / range;

      final y = size.height -
          (normalized * (size.height - 12)) -
          6;

      points.add(Offset(x, y));
    }

    final path = Path()
      ..moveTo(points.first.dx, points.first.dy);

    for (int i = 1; i < points.length; i++) {
      path.lineTo(
        points[i].dx,
        points[i].dy,
      );
    }

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, linePaint);

    final pointPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.fill;

    for (final point in points) {
      canvas.drawCircle(point, 3.5, pointPaint);
    }

    final last = points.last;

    canvas.drawCircle(
      last,
      6,
      Paint()
        ..color = lineColor.withValues(alpha: .2),
    );

    canvas.drawCircle(last, 3.5, pointPaint);
  }

  @override
  bool shouldRepaint(covariant _MmrChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.gridColor != gridColor;
  }
}


class _LoadList extends StatefulWidget {
  const _LoadList(this.load, this.display);
  final Future<Json> Function() load;
  final List<Widget> Function(
    BuildContext context,
    Json data,
    VoidCallback reload,
  )
  display;
  @override
  State<_LoadList> createState() => _LoadListState();
}

class _LoadListState extends State<_LoadList> {
  late Future<Json> _data = widget.load();
  void _reload() {
    if (mounted) setState(() => _data = widget.load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return PageBody(
          fill: false,
          maxWidth: 550,
          children: widget.display(context, snapshot.data!, _reload),
        );
      }
      if (snapshot.hasError) {
        return PageBody(
          children: [
            const Spacer(),
            muted(context, '${snapshot.error}', center: true),
            const SizedBox(height: 13),
            ActionButton('Обновить', _reload, secondary: true),
            const Spacer(),
          ],
        );
      }
      return const Center(child: CircularProgressIndicator());
    },
  );
}

class RankingPage extends StatefulWidget {
  const RankingPage(this.session, {super.key});

  final Session session;

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  Session get session => widget.session;

  late Future<Json> _data = _load();

  Future<Json> _load() => session.client.call('/rating');

  Future<void> _reload() async {
    if (!mounted) return;

    final request = _load();
    setState(() => _data = request);

    try {
      await request;
    } catch (_) {
      // Ошибка отображается в FutureBuilder.
    }
  }

  int? _place(Json player) => int.tryParse('${player['place']}');

  bool _isMe(Json player) {
    final id = session.profile?['id'];

    return id != null && player['id'] != null && '${player['id']}' == '$id';
  }

  Color _medal(int place) {
    return switch (place) {
      1 => const Color(0xffD5A344),
      2 => const Color(0xff929EAE),
      3 => const Color(0xffB77E55),
      _ => Palette.of(context).muted,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final desktop = isDesktopLayout(context);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: desktop ? 1180 : 660),
            child: Column(
              children: [
                _header(),

                Expanded(
                  child: FutureBuilder<Json>(
                    future: _data,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _error();
                      }

                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final players =
                          (snapshot.data!['players'] as List? ?? const [])
                              .map(object)
                              .toList();

                      Json? me;

                      for (final player in players) {
                        if (_isMe(player)) {
                          me = player;
                          break;
                        }
                      }

                      final current = me ?? session.profile;
                      final standings = [
                        if (players.isEmpty)
                          _empty()
                        else ...[
                          _podium(players),
                          const SizedBox(height: 28),
                          _tableHeader(),
                          const SizedBox(height: 8),
                          for (final player in players)
                            if (!const [1, 2, 3].contains(_place(player)))
                              _playerRow(player),
                        ],
                      ];
                      if (desktop) {
                        return RefreshIndicator(
                          onRefresh: _reload,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              _heading(),
                              const SizedBox(height: 24),
                              DesktopColumns(
                                primaryFlex: 5,
                                secondaryFlex: 2,
                                primary: DesktopCard(
                                  child: desktopStack(standings),
                                ),
                                secondary: current == null
                                    ? const SizedBox.shrink()
                                    : _myPosition(current, desktop: true),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children: [
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: _reload,
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  20,
                                  24,
                                ),
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  _heading(),

                                  const SizedBox(height: 26),

                                  ...standings,
                                ],
                              ),
                            ),
                          ),

                          if (current != null) _myPosition(current),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
      child: Row(
        children: [
          IconButton.outlined(
            tooltip: 'Назад',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.chevron_left_rounded),
          ),

          const Expanded(
            child: Text(
              'Рейтинг',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),

          IconButton.outlined(
            tooltip: 'Обновить',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }

  Widget _heading() {
    final p = Palette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              session.online ? Icons.language_rounded : Icons.devices_rounded,
              size: 15,
              color: p.muted,
            ),

            const SizedBox(width: 6),

            Text(
              session.online ? 'ГЛОБАЛЬНЫЙ РЕЙТИНГ' : 'ЛОКАЛЬНЫЙ РЕЙТИНГ',
              style: TextStyle(
                color: p.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        const Text(
          'Рейтинг игроков',
          style: TextStyle(
            fontSize: 32,
            height: 1.1,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.4,
          ),
        ),

        const SizedBox(height: 8),

        Text(
          'Лучшие игроки DotWar по рейтингу MMR',
          style: TextStyle(color: p.muted, fontSize: 14, height: 1.4),
        ),
      ],
    );
  }

  Widget _podium(List<Json> players) {
    final leaders = <int, Json>{};

    for (final player in players) {
      final place = _place(player);

      if (place != null && place >= 1 && place <= 3) {
        leaders[place] = player;
      }
    }

    if (leaders.isEmpty) {
      return const SizedBox.shrink();
    }

    final order = [2, 1, 3].where(leaders.containsKey).toList();

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: order.length * 180.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < order.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),

              Expanded(child: _podiumCard(leaders[order[i]]!, order[i])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _podiumCard(Json player, int place) {
    final p = Palette.of(context);
    final color = _medal(place);
    final first = place == 1;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (first) ...[
          Icon(Icons.emoji_events_rounded, color: color, size: 29),
          const SizedBox(height: 6),
        ],

        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: first ? 2.5 : 1.8),
              ),
              child: Avatar(
                value: player['avatar'] as String? ?? '',
                size: first ? 68 : 53,
              ),
            ),

            Positioned(
              bottom: -8,
              child: Container(
                width: 25,
                height: 25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.bg, width: 2),
                ),
                child: Text(
                  '$place',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        Text(
          _isMe(player) ? 'Вы' : '${player['name']}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.ink,
            fontWeight: FontWeight.w800,
            fontSize: first ? 16 : 14,
          ),
        ),

        const SizedBox(height: 4),

        Text(
          '${player['rank'] ?? '—'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: p.muted, fontSize: 11),
        ),

        const SizedBox(height: 12),

        Container(
          width: double.infinity,
          height: switch (place) {
            1 => 116,
            2 => 91,
            _ => 76,
          },
          decoration: BoxDecoration(
            color: color.withValues(alpha: p.dark ? .13 : .09),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: .40)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${player['mmr'] ?? '—'}',
                maxLines: 1,
                style: TextStyle(
                  color: p.ink,
                  fontSize: first ? 27 : 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.8,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                'MMR',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tableHeader() {
    final p = Palette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Топ 100',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -.5,
          ),
        ),

        const SizedBox(height: 16),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  '#',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ),

              Expanded(
                child: Text(
                  'ИГРОК',
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ),

              Text(
                'MMR',
                style: TextStyle(
                  color: p.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _playerRow(Json player) {
    final p = Palette.of(context);
    final me = _isMe(player);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: me
            ? p.red.withValues(alpha: .07)
            : p.tile.withValues(alpha: .45),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: me ? p.red.withValues(alpha: .45) : p.line),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '${player['place'] ?? '—'}',
              style: TextStyle(
                color: me ? p.red : p.muted,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),

          Avatar(value: player['avatar'] as String? ?? '', size: 40),

          const SizedBox(width: 11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${player['name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  me ? '${player['rank']} · Вы' : '${player['rank']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          Text(
            '${player['mmr'] ?? '—'}',
            style: TextStyle(
              color: p.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _myPosition(Json player, {bool desktop = false}) {
    final p = Palette.of(context);

    return Container(
      padding: desktop
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(20, 13, 20, 12),
      decoration: desktop
          ? null
          : BoxDecoration(
              color: p.bg,
              border: Border(top: BorderSide(color: p.line)),
            ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.red.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.red.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            Container(
              width: 45,
              height: 45,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.red.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Text(
                    player['place'] == null ? '—' : '#${player['place']}',
                    style: TextStyle(
                      color: p.red,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ваша позиция',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    '${player['rank'] ?? 'Без ранга'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${player['mmr'] ?? '—'}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.7,
                  ),
                ),

                Text(
                  'MMR',
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    final p = Palette.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 55),
      child: Column(
        children: [
          Icon(Icons.emoji_events_outlined, size: 48, color: p.muted),

          const SizedBox(height: 16),

          const Text(
            'Рейтинг пока пуст',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),

          const SizedBox(height: 8),

          muted(
            context,
            'Завершайте рейтинговые игры,\nчтобы попасть в таблицу лидеров.',
            center: true,
          ),
        ],
      ),
    );
  }

  Widget _error() {
    final p = Palette.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 42, color: p.muted),

            const SizedBox(height: 16),

            const Text(
              'Не удалось загрузить рейтинг',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 16),

            ActionButton(
              'Повторить',
              _reload,
              secondary: true,
              icon: Icons.refresh_rounded,
            ),
          ],
        ),
      ),
    );
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('История игр')),
    body: _LoadList(() => session.client.call('/history'), (
      context,
      data,
      reload,
    ) {
      final history = (data['history'] as List).map(object).toList();
      return [
        const SizedBox(height: 10),
        if (history.isEmpty)
          muted(context, 'Здесь появятся завершённые партии.'),
        for (final record in history) ...[
          Builder(
            builder: (_) {
              final game = Game.fromJson(object(record['game']));
              return Panel(
                onTap: () => pushPage(context, ReportPage(game)),
                child: Row(
                  children: [
                    Icon(
                      record['rated'] == true
                          ? Icons.emoji_events_outlined
                          : Icons.sports_esports_outlined,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            game.players.join(' · '),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          muted(
                            context,
                            '${record['rated'] == true ? 'Рейтинговая' : 'Обычная'} · ${record['mode']}',
                            size: 13,
                          ),
                          muted(
                            context,
                            dateLabel(record['time'] as String),
                            size: 12,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ];
    }),
  );
}

class FriendsPage extends StatefulWidget {
  const FriendsPage(this.session, {super.key});
  final Session session;

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}


class _FriendsPageState extends State<FriendsPage> {
  Session get session => widget.session;

  late Future<Json> _data;
  late final Timer _refreshTimer;

  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();

    _data = _load();

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
          (_) {
        if (session.online &&
            ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_reload());
        }
      },
    );
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<Json> _load() async {
    try {
      return await session.client.call('/friends');
    } catch (error) {
      return {'notice': error.toString()};
    }
  }

  Future<void> _reload() async {
    setState(() => _data = _load());
    await _data;
  }

  Future<void> _addFriend() async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Добавить в друзья'),
        content: _FriendIdForm(session),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );

    if (!mounted || sent != true) return;

    toast(context, 'Запрос отправлен');
    await _reload();
  }

  Future<void> _call(
      BuildContext context,
      String route,
      Json data,
      VoidCallback reload, [
        String? message,
      ]) async {
    try {
      await session.client.call(route, data);

      if (context.mounted) {
        if (message != null) toast(context, message);
        reload();
      }
    } catch (e) {
      if (context.mounted) toast(context, e);
    }
  }

  Future<void> _play(
      BuildContext context,
      VoidCallback reload, {
        String? id,
        String? friend,
      }) async {
    try {
      var size = 10;

      if (friend != null) {
        final selected = await showDialog<int>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (context, set) => AlertDialog(
              title: const Text('Дружеская игра'),
              content: BoardSize(
                size,
                    (value) => set(() => size = value),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, size),
                  child: const Text('Пригласить'),
                ),
              ],
            ),
          ),
        );

        if (selected == null || !context.mounted) return;
        size = selected;
      }

      final response = await session.client.call(
        id != null ? '/rooms/join' : '/rooms/create',
        id != null
            ? {'room': id}
            : {
          'size': size,
          'friend': friend,
          'rated': false,
        },
      );

      if (context.mounted) {
        await pushPage(
          context,
          MatchPage.network(
            response,
            session.client,
            mode: 'Дружеская игра',
            record: null,
          ),
        );
      }

      if (context.mounted) reload();
    } catch (e) {
      if (context.mounted) toast(context, e);
    }
  }

  // ============================================================
  // ОСНОВНОЙ ЭКРАН
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktopLayout(context);
    final p = Palette.of(context);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: desktop ? 1100 : 550,
            ),
            child: Column(
              children: [
                // ПОИСК И УПРАВЛЕНИЕ

                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    15,
                    18,
                    0,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 50,
                        height: 50,
                        child: IconButton.outlined(
                          tooltip: 'Назад',
                          onPressed: () =>
                              Navigator.maybePop(context),
                          style: IconButton.styleFrom(
                            foregroundColor: p.ink,
                            side: BorderSide(color: p.line),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            size: 25,
                          ),
                        ),
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            color: p.dark
                                ? p.tile.withValues(alpha: .5)
                                : const Color(0xfffffdf9),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: p.line),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (value) {
                              setState(() {
                                _query =
                                    value.trim().toLowerCase();
                              });
                            },
                            textInputAction: TextInputAction.search,
                            style: TextStyle(
                              color: p.ink,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Поиск контактов...',
                              hintStyle: TextStyle(
                                color: p.muted,
                                fontSize: 14,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: p.muted,
                                size: 21,
                              ),
                              prefixIconConstraints:
                              const BoxConstraints(
                                minWidth: 43,
                              ),
                              suffixIcon: _query.isNotEmpty
                                  ? IconButton(
                                onPressed: () =>
                                    _searchController.clear(),
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: p.muted,
                                ),
                              )
                                  : null,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding:
                              const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 10),

                      if (desktop)
                        SizedBox(
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _addFriend,
                            icon: const Icon(Icons.person_add_alt_1),
                            label: const Text('Добавить'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 50),
                              maximumSize: const Size(double.infinity, 50),
                              padding: const EdgeInsets.symmetric(horizontal: 17),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          width: 50,
                          height: 50,
                          child: IconButton.filled(
                            tooltip: 'Добавить в друзья',
                            onPressed: _addFriend,
                            style: IconButton.styleFrom(
                              backgroundColor: p.red,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            icon: const Icon(
                              Icons.person_add_alt_1,
                              size: 21,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // ЗАГОЛОВОК

                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    22,
                    23,
                    22,
                    17,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Друзья',
                              style: TextStyle(
                                color: p.ink,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.7,
                              ),
                            ),
                          ],
                        ),
                      ),

                    ],
                  ),
                ),

                // СПИСКИ

                Expanded(
                  child: FutureBuilder<Json>(
                    future: _data,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState ==
                          ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return Center(
                          child: CircularProgressIndicator(
                            color: p.red,
                          ),
                        );
                      }

                      final (contacts, requests) = _sections(
                        snapshot.data ??
                            {'notice': '${snapshot.error}'},
                      );

                      return RefreshIndicator(
                        color: p.red,
                        backgroundColor: p.bg,
                        onRefresh: _reload,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(
                            18,
                            0,
                            18,
                            28,
                          ),
                          physics:
                          const AlwaysScrollableScrollPhysics(),
                          children: [
                            if (desktop)
                              Row(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _sectionCard(
                                      context,
                                      title: 'Контакты',
                                      subtitle:
                                      'Ваши друзья и игроки',
                                      icon: Icons.people_outline_rounded,
                                      child: Column(
                                        children: contacts,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(width: 20),

                                  Expanded(
                                    child: _sectionCard(
                                      context,
                                      title: 'Входящие',
                                      subtitle:
                                      'Запросы и приглашения',
                                      icon: Icons.inbox_outlined,
                                      child: Column(
                                        children: requests,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else ...[
                              _sectionCard(
                                context,
                                title: 'Контакты',
                                subtitle: 'Ваши друзья и игроки',
                                icon: Icons.people_outline_rounded,
                                child: Column(
                                  children: contacts,
                                ),
                              ),

                              const SizedBox(height: 22),

                              _sectionCard(
                                context,
                                title: 'Входящие',
                                subtitle: 'Запросы и приглашения',
                                icon: Icons.inbox_outlined,
                                child: Column(
                                  children: requests,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // КАРТОЧКА РАЗДЕЛА
  // ============================================================

  Widget _sectionCard(
      BuildContext context, {
        required String title,
        required String subtitle,
        required IconData icon,
        required Widget child,
      }) {
    final p = Palette.of(context);

    return Container(
      decoration: BoxDecoration(
        color: p.dark
            ? p.tile.withValues(alpha: .35)
            : const Color(0xfffffdf9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              16,
              17,
              16,
              15,
            ),
            child: Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: p.red.withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    icon,
                    color: p.red,
                    size: 23,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: p.ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: p.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Divider(
            height: 1,
            color: p.line,
          ),

          Padding(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ФОРМИРОВАНИЕ СПИСКОВ
  // ============================================================

  (List<Widget>, List<Widget>) _sections(Json data) {
    Iterable<Json> players(String key) =>
        (data[key] as List? ?? const []).map(object);

    final friends = players('friends');
    final pending = players('pending');
    final invites = players('invites');
    final blocked = players('blocked');

    final p = Palette.of(context);

    final sections = [
      (
      'В сети',
      'Сейчас никого нет в сети',
      Icons.circle,
      p.dark
          ? const Color(0xff83cb9d)
          : const Color(0xff33794f),
      friends.where((friend) => friend['online'] == true),
      ),
      (
      'Не в сети',
      'Нет друзей не в сети',
      Icons.radio_button_unchecked_rounded,
      p.muted,
      friends.where((friend) => friend['online'] != true),
      ),
      (
      'Заблокированные',
      'Нет заблокированных пользователей',
      Icons.block_rounded,
      p.red,
      blocked,
      ),
    ];

    void reload() => unawaited(_reload());

    final contacts = <Widget>[
      for (final (label, empty, icon, color, members)
      in sections)
        _friendGroup(
          label,
          empty,
          icon,
          color,
          members,
          reload,
        ),

      if (data['notice'] case final String notice)
        _notice(notice),
    ];

    final requests = <Widget>[
      if (invites.isEmpty && pending.isEmpty)
        _emptyState(
          icon: Icons.inbox_outlined,
          title: 'Пока ничего нет',
          subtitle:
          'Здесь появятся запросы в друзья '
              'и приглашения в игру.',
        ),

      if (invites.isNotEmpty)
        _listHeading('Приглашения в игру'),

      for (final invite in invites)
        _requestTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: p.red.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.sports_esports_outlined,
              color: p.red,
            ),
          ),
          title: '${invite['name']} приглашает в игру',
          subtitle: 'Приглашение в дружескую игру',
          actions: [
            _actionButton(
              icon: Icons.check_rounded,
              tooltip: 'Принять',
              color: const Color(0xff33794f),
              onTap: () => _play(
                context,
                reload,
                id: invite['room'] as String,
              ),
            ),
            _actionButton(
              icon: Icons.close_rounded,
              tooltip: 'Отклонить',
              color: p.red,
              onTap: () => _call(
                context,
                '/friends/invite/decline',
                {'room': invite['room']},
                reload,
                'Приглашение отклонено',
              ),
            ),
          ],
        ),

      if (pending.isNotEmpty)
        _listHeading('Запросы в друзья'),

      for (final player in pending)
        _requestTile(
          leading: Avatar(
            value: player['avatar'] as String? ?? '',
            size: 44,
          ),
          title: '${player['name']}',
          subtitle: 'ID ${player['id']}',
          actions: [
            _actionButton(
              icon: Icons.check_rounded,
              tooltip: 'Принять',
              color: const Color(0xff33794f),
              onTap: () => _call(
                context,
                '/friends/answer',
                {
                  'id': player['id'],
                  'accept': true,
                },
                reload,
                'Запрос принят',
              ),
            ),
            _actionButton(
              icon: Icons.close_rounded,
              tooltip: 'Отклонить',
              color: p.red,
              onTap: () => _call(
                context,
                '/friends/answer',
                {
                  'id': player['id'],
                  'accept': false,
                },
                reload,
                'Запрос отклонён',
              ),
            ),
          ],
        ),
    ];

    return (contacts, requests);
  }

  // ============================================================
  // ЗАГОЛОВОК ВХОДЯЩИХ
  // ============================================================

  Widget _listHeading(String title) {
    final p = Palette.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 12, 5, 11),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 17,
            decoration: BoxDecoration(
              color: p.red,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            title,
            style: TextStyle(
              color: p.ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ГРУППА ДРУЗЕЙ
  // ============================================================

  Widget _friendGroup(
      String label,
      String empty,
      IconData icon,
      Color color,
      Iterable<Json> members,
      VoidCallback reload,
      ) {
    final searching = _query.isNotEmpty;

    final matches = members.where((player) {
      if (!searching) return true;

      return [player['name'], player['id']].any(
            (value) =>
        value is String &&
            value.toLowerCase().contains(_query),
      );
    }).toList();

    final p = Palette.of(context);

    final blocked = icon == Icons.block_rounded;

    final background = p.dark
        ? p.tile.withValues(alpha: .45)
        : const Color(0xfffffdf9);

    final keyQuery = searching ? _query : 'all';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          hoverColor: Colors.transparent,
          highlightColor: p.red.withValues(alpha: .04),
          splashFactory: InkRipple.splashFactory,
        ),
        child: ExpansionTile(
          key: PageStorageKey(
            'friend-group-$label-$keyQuery',
          ),
          initiallyExpanded: searching && matches.isNotEmpty,
          tilePadding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 5,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(
            12,
            0,
            12,
            10,
          ),
          backgroundColor: background,
          collapsedBackgroundColor: background,
          shape: const RoundedRectangleBorder(),
          collapsedShape: const RoundedRectangleBorder(),
          iconColor: p.muted,
          collapsedIconColor: p.muted,
          leading: Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 19,
              color: color,
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: p.dark ? p.tile : const Color(0xffeee9e2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${matches.length}',
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          children: [
            Divider(
              height: 1,
              color: p.line,
            ),

            if (matches.isEmpty)
              _emptyState(
                icon: searching
                    ? Icons.search_off_rounded
                    : icon,
                title: searching
                    ? 'Ничего не найдено'
                    : empty,
                subtitle: searching
                    ? 'Попробуйте изменить поисковый запрос'
                    : null,
                compact: true,
              ),

            for (int i = 0; i < matches.length; i++) ...[
              _friendTile(
                matches[i],
                blocked: blocked,
                reload: reload,
              ),
              if (i != matches.length - 1)
                Divider(
                  height: 1,
                  color: p.line,
                  indent: 55,
                  endIndent: 5,
                ),
            ],
          ],
        ),
      ),
    );
  }

  // ============================================================
  // СТРОКА ДРУГА
  // ============================================================

  Widget _friendTile(
      Json player, {
        required bool blocked,
        required VoidCallback reload,
      }) {
    final p = Palette.of(context);

    final online = player['online'] == true;
    final id = player['id']?.toString() ?? '';
    final name = player['name']?.toString() ?? 'Игрок';

    final statusColor = online
        ? (p.dark
        ? const Color(0xff83cb9d)
        : const Color(0xff33794f))
        : p.muted;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 3,
        vertical: 8,
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Avatar(
                value: player['avatar'] as String? ?? '',
                size: 43,
              ),

              if (!blocked)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: p.dark ? p.tile : Colors.white,
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  blocked
                      ? 'ID $id · Заблокирован'
                      : online
                      ? 'ID $id · В сети'
                      : 'ID $id',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),

          if (!blocked)
            IconButton.filledTonal(
              tooltip: 'Пригласить в игру',
              onPressed: () => _play(
                context,
                reload,
                friend: id,
              ),
              style: IconButton.styleFrom(
                backgroundColor: p.red.withValues(alpha: .09),
                foregroundColor: p.red,
                minimumSize: const Size(41, 41),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(
                Icons.sports_esports_outlined,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // ВХОДЯЩИЙ ЗАПРОС ИЛИ ПРИГЛАШЕНИЕ
  // ============================================================

  Widget _requestTile({
    required Widget leading,
    required String title,
    required String subtitle,
    required List<Widget> actions,
  }) {
    final p = Palette.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 5),

          ...actions,
        ],
      ),
    );
  }

  // ============================================================
  // КНОПКИ ДЕЙСТВИЙ
  // ============================================================

  Widget _actionButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: color.withValues(alpha: .10),
          foregroundColor: color,
          minimumSize: const Size(37, 37),
          maximumSize: const Size(37, 37),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        icon: Icon(icon, size: 19),
      ),
    );
  }

  // ============================================================
  // ПУСТОЕ СОСТОЯНИЕ
  // ============================================================

  Widget _emptyState({
    required IconData icon,
    required String title,
    String? subtitle,
    bool compact = false,
  }) {
    final p = Palette.of(context);

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: compact ? 15 : 25,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 39 : 53,
            height: compact ? 39 : 53,
            decoration: BoxDecoration(
              color: p.tile,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              icon,
              size: compact ? 19 : 25,
              color: p.muted,
            ),
          ),

          const SizedBox(height: 11),

          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.ink,
              fontSize: compact ? 12.5 : 14,
              fontWeight: FontWeight.w700,
            ),
          ),

          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.muted,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ОШИБКА ЗАГРУЗКИ
  // ============================================================

  Widget _notice(String notice) {
    final p = Palette.of(context);

    return Container(
      margin: const EdgeInsets.only(top: 5),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.red.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.red.withValues(alpha: .2),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: p.red,
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              notice,
              style: TextStyle(
                color: p.ink,
                fontSize: 12,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Обновить',
            onPressed: _reload,
            icon: Icon(
              Icons.refresh_rounded,
              color: p.red,
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendIdForm extends StatefulWidget {
  const _FriendIdForm(this.session);

  final Session session;

  @override
  State<_FriendIdForm> createState() => _FriendIdFormState();
}

class _FriendIdFormState extends State<_FriendIdForm> {
  final _id = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final id = _id.text.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(id)) {
      toast(context, 'Введите ID из восьми букв или цифр');
      return;
    }
    setState(() => _busy = true);
    try {
      if (!await widget.session.connectOnline(interactive: true)) {
        if (mounted) {
          toast(context, 'Для отправки запроса нужно подключение к интернету');
        }
        return;
      }
      if (!mounted) return;
      if (widget.session.profile == null) {
        Navigator.popUntil(context, (route) => route.isFirst);
        toast(context, 'Войдите, чтобы добавить друга');
        return;
      }
      await widget.session.client.call('/friends/request', {'id': id});
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) toast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Field(
        _id,
        'ID пользователя',
        Icons.person_add_alt_1_outlined,
        maxLength: 8,
        onSubmit: _send,
      ),
      const SizedBox(height: 8),
      ActionButton(
        _busy ? 'Отправляем…' : 'Добавить по ID',
        _busy ? null : _send,
      ),
    ],
  );
}
