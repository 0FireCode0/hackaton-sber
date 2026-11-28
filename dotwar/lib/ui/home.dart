import 'dart:async';

import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/session.dart';
import 'auth.dart';
import 'design.dart';
import 'desktop.dart';
import 'lobby.dart';
import 'match.dart';
import 'turn_settings.dart';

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

  static final _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final appearance = _appearance(context);
      final application = _application(context);
      final desktop = isDesktopLayout(context);
      return Scaffold(
        backgroundColor: Palette.of(context).bg,
        appBar: AppBar(centerTitle: true, title: const Text('Настройки')),
        body: PageBody(
          fill: false,
          maxWidth: desktop ? 1000 : 550,
          children: [
            if (desktop)
              DesktopColumns(primary: appearance, secondary: application)
            else ...[
              appearance,
              const SizedBox(height: 26),
              application,
            ],
            const SizedBox(height: 26),
            _management(context),
            const SizedBox(height: 36),
            _footer(context),
          ],
        ),
      );
    },
  );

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
                            'DotWar',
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
  // ПРИЛОЖЕНИЕ
  // ──────────────────────────────────────────

  Widget _application(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _packageInfo,
      builder: (context, snapshot) {
        final info = snapshot.data;

        final version = info == null
            ? null
            : info.buildNumber.isEmpty
            ? info.version
            : '${info.version} (${info.buildNumber})';

        return _section(context, 'Приложение', [
          _row(
            context,
            icon: Icons.info_outline_rounded,
            title: 'О приложении',
            subtitle: 'Информация о DotWar',
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'DotWar',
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
              applicationName: 'DotWar',
              applicationVersion: version,
              applicationIcon: const Mark(size: 44),
            ),
          ),
          if (version != null)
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
        icon: Icons.logout_rounded,
        title: 'Выйти из аккаунта',
        subtitle: 'Завершить текущую сессию',
        destructive: true,
        onTap: () => _confirmLogout(context, session),
      ),
    ]);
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
        VoidCallback? onTap,
        Widget? trailing,
        bool destructive = false,
      }) {
    final p = Palette.of(context);
    final foreground = destructive ? p.red : p.ink;

    return InkWell(
      onTap: onTap,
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
              if (trailing != null)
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
            'DotWar',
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


class ProfilePage extends StatefulWidget {
  const ProfilePage(this.session, {super.key});

  final Session session;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Session get session => widget.session;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshProfile(silent: true));
  }

  Future<void> _refreshProfile({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      await session.refreshProfile();
    } on ApiError catch (error) {
      if (!silent && mounted) toast(context, error);
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final desktop = isDesktopLayout(context);
      final friends = _destination(
        'Друзья',
        'Контакты и приглашения',
        Icons.people_alt_outlined,
        () => pushPage(context, FriendsPage(session)),
      );
      final history = _destination(
        'Полная история игр',
        'Все матчи, соперники и результаты',
        Icons.history_rounded,
        () => pushPage(context, HistoryPage(session)),
      );
      return Scaffold(
        backgroundColor: Palette.of(context).bg,
        appBar: AppBar(
          centerTitle: true,
          title: const Text('Профиль'),
          actions: [
            IconButton(
              tooltip: 'Обновить профиль',
              onPressed: _refreshProfile,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: 'Редактировать профиль',
              onPressed: () => pushPage(context, ProfileForm(session)),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        body: PageBody(
          fill: false,
          maxWidth: desktop ? 1000 : 550,
          children: [
            const SizedBox(height: 10),
            _hero(context, session.profile ?? {}, desktop: desktop),
            const SizedBox(height: 24),
            if (desktop)
              DesktopColumns(primary: history, secondary: friends)
            else ...[
              history,
              const SizedBox(height: 12),
              friends,
            ],
          ],
        ),
      );
    },
  );

  Widget _hero(BuildContext context, Json profile, {required bool desktop}) {
    final p = Palette.of(context);
    final id = session.online ? profile['id'] as String? : null;
    final rank = profile['rank'] as String?;
    final mmr = profile['mmr'];
    final place = profile['place'];
    final identity = Row(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: p.red.withValues(alpha: .3), width: 1.5),
          ),
          child: Avatar(value: profile['avatar'] as String? ?? '', size: 70),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                session.label,
                style: TextStyle(
                  fontSize: desktop ? 25 : 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              muted(context, session.online ? 'Онлайн-аккаунт' : 'Локальный профиль'),
            ],
          ),
        ),
      ],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            if (rank != null) Chip(label: Text(rank)),
            if (mmr != null) Chip(label: Text('$mmr MMR')),
            if (place is int && place > 0) Chip(label: Text('Топ $place')),
          ],
        ),
        const SizedBox(height: 8),
        if (id != null)
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: id));
              if (context.mounted) toast(context, 'ID скопирован');
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: Text('ID: $id'),
          )
        else
          muted(context, 'ID для друзей доступен в онлайн-аккаунте.'),
      ],
    );
    return DesktopCard(
      child: desktop
          ? DesktopColumns(primary: identity, secondary: details)
          : desktopStack([identity, const SizedBox(height: 16), details]),
    );
  }

  Widget _destination(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) => Panel(
    onTap: onTap,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
    ),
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
    setState(() {
      _data = request;
    });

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

class HistoryPage extends StatefulWidget {
  const HistoryPage(this.session, {super.key});

  final Session session;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<Json> _data = widget.session.loadHistory();

  void _reload() => setState(() => _data = widget.session.loadHistory());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('История игр'),
      actions: [
        IconButton(
          tooltip: 'Обновить',
          onPressed: _reload,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: FutureBuilder<Json>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: muted(context, '${snapshot.error}', center: true));
        }
        final data = snapshot.data;
        if (data == null) return const Center(child: CircularProgressIndicator());
        final history = (data['history'] as List).map(object);
        return PageBody(
          fill: false,
          maxWidth: isDesktopLayout(context) ? 850 : 550,
          children: [
            const SizedBox(height: 10),
            if (data['notice'] case final String notice) ...[
              muted(context, notice),
              const SizedBox(height: 12),
            ],
            if (history.isEmpty)
              muted(context, 'Здесь появятся завершённые партии.'),
            for (final record in history) ...[
              _record(context, record),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    ),
  );

  Widget _record(BuildContext context, Json record) {
    final game = Game.fromJson(object(record['game']));
    final winners = game.winners;
    final outcome = winners.length == 1
        ? 'Победил ${game.players[winners.single]}'
        : 'Ничья';
    final areas = game.scores2.map(formatArea).join(' / ');
    final rated = record['rated'] == true;
    final status = rated ? 'Рейтинговая' : 'Обычная';
    final details = [
      status,
      if (record['mode'] case final String mode when mode != status) mode,
      game.treasures.isEmpty ? 'Классика' : 'Сокровища',
    ].join(' · ');
    return Panel(
      onTap: () => pushPage(context, ReportPage(game)),
      child: Row(
        children: [
          Icon(
            rated ? Icons.emoji_events_outlined : Icons.sports_esports_outlined,
            color: Palette.of(context).red,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.players.join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                muted(context, '$outcome · $areas кл²', size: 13),
                muted(context, details, size: 13),
                muted(context, dateLabel(record['time'] as String), size: 12),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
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
  int _pending = 0;
  late final Timer _refreshTimer;

  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();

    _data = _load();

    _refreshTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (session.online &&
          _pending == 0 &&
          ModalRoute.of(context)?.isCurrent != false) {
        unawaited(_reload());
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<Json> _load() async {
    if (!session.online) {
      return {'notice': 'Войдите в онлайн-аккаунт, чтобы увидеть друзей и запросы.'};
    }
    _pending++;
    try {
      return await session.client.call('/friends');
    } on ApiError catch (error) {
      return {'notice': error.message};
    } finally {
      _pending--;
    }
  }

  Future<void> _reload() async {
    if (!mounted) return;
    final request = _load();
    setState(() {
      _data = request;
    });
    try {
      await request;
    } catch (_) {
      // The current FutureBuilder displays the error.
    }
  }

  Future<void> _addFriend() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Добавить в друзья'),
      content: SizedBox(
        width: 400,
        child: _FriendIdForm(session, () => unawaited(_reload())),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    ),
  );

  Future<void> _call(
    BuildContext context,
    String route,
    Json data,
    VoidCallback reload, [
    String? message,
  ]) async {
    try {
      if (!session.online) {
        throw const ApiError('Запросы доступны в онлайн-аккаунте');
      }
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
      if (!session.online) {
        throw const ApiError('Дружеская игра доступна в онлайн-аккаунте');
      }
      var size = 10;
      var treasures = false;
      var turnSeconds = Game.defaultTurnSeconds;
      final turnClock =
          friend != null &&
          (await session.client.call('/health'))['turnClock'] == true;
      if (!context.mounted) return;
      if (friend != null) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (context, set) => AlertDialog(
              title: const Text('Дружеская игра'),
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BoardSize(size, (value) => set(() => size = value)),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Сокровища'),
                    value: treasures,
                    onChanged: (value) => set(() => treasures = value),
                  ),
                  if (turnClock) ...[
                    const SizedBox(height: 12),
                    TurnTimeField(
                      turnSeconds,
                      (value) => set(() => turnSeconds = value),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Пригласить'),
                ),
              ],
            ),
          ),
        );
        if (confirmed != true || !context.mounted) return;
      }

      final response = await session.client.call(
        id != null ? '/rooms/join' : '/rooms/create',
        id != null
            ? {'room': id}
            : {
                'size': size,
                'friend': friend,
                'rated': false,
                if (treasures) 'treasures': true,
                if (turnClock) 'turnSeconds': turnSeconds,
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
                                      tooltip: 'Очистить поиск',
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _query = '');
                                      },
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
                        child: Text(
                          'Друзья',
                          style: TextStyle(
                            color: p.ink,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.7,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Обновить',
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh_rounded),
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

    final friends = players('friends').toList();
    final pending = players('pending');
    final invites = players('invites');
    final hasPresence = friends.any((friend) => friend['online'] is bool);
    final unknown = friends.where((friend) => friend['online'] is! bool);

    final p = Palette.of(context);

    final sections = [
      if (hasPresence) ...[
        (
          'В сети',
          'Сейчас никого нет в сети',
          Icons.circle,
          p.dark ? const Color(0xff83cb9d) : const Color(0xff33794f),
          friends.where((friend) => friend['online'] == true),
        ),
        (
          'Не в сети',
          'Нет друзей не в сети',
          Icons.radio_button_unchecked_rounded,
          p.muted,
          friends.where((friend) => friend['online'] == false),
        ),
      ],
      if (!hasPresence || unknown.isNotEmpty)
        (
          hasPresence ? 'Статус неизвестен' : 'Ваши друзья',
          'Список друзей пока пуст.',
          Icons.people_outline_rounded,
          p.muted,
          unknown,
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
          title: invite['treasures'] == true
              ? '${invite['name']} приглашает в игру с сокровищами'
              : '${invite['name']} приглашает в игру',
          subtitle: switch (invite['turnSeconds']) {
            final int seconds when seconds > 0 => '$seconds сек. на ход',
            _ => 'Приглашение в дружескую игру',
          },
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
          title: _playerName(player),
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

  String _playerName(Json player) {
    final name = player['name'] as String?;
    return name == null || name.isEmpty ? '${player['login']}' : name;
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

    final background = p.dark
        ? p.tile.withValues(alpha: .45)
        : const Color(0xfffffdf9);

    final keyQuery = !searching ? 'all' : matches.isEmpty ? 'empty' : 'matches';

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
          initiallyExpanded: matches.isNotEmpty,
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
        required VoidCallback reload,
      }) {
    final p = Palette.of(context);

    final online = player['online'];
    final id = player['id'] as String;
    final name = _playerName(player);

    final statusColor = online == true
        ? (p.dark ? const Color(0xff83cb9d) : const Color(0xff33794f))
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

              if (online is bool)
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
                  online == true ? 'ID $id · В сети' : 'ID $id',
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

          IconButton.filledTonal(
            tooltip: 'Пригласить в игру',
            onPressed: () => _play(context, reload, friend: id),
            style: IconButton.styleFrom(
              backgroundColor: p.red.withValues(alpha: .09),
              foregroundColor: p.red,
              minimumSize: const Size(41, 41),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.sports_esports_outlined, size: 20),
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
        ],
      ),
    );
  }
}

class _FriendIdForm extends StatefulWidget {
  const _FriendIdForm(this.session, this.reload);

  final Session session;
  final VoidCallback reload;

  @override
  State<_FriendIdForm> createState() => _FriendIdFormState();
}

class _FriendIdFormState extends State<_FriendIdForm> {
  final _id = TextEditingController();
  bool _busy = false;
  Json? _result;
  String? _searchedId;

  String get _enteredId => _id.text
      .trim()
      .replaceFirst(RegExp(r'^ID\s*:\s*', caseSensitive: false), '')
      .toUpperCase();

  @override
  void initState() {
    super.initState();
    _id.addListener(() {
      if (_result != null && _enteredId != _searchedId) {
        setState(() => _result = null);
      }
    });
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _find() => _request(send: false);

  Future<void> _request({required bool send}) async {
    if (_busy) return;
    final id = _enteredId;
    if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(id)) {
      toast(context, 'Введите ID из восьми букв или цифр');
      return;
    }
    setState(() {
      _busy = true;
      if (!send) _result = null;
    });
    try {
      if (!await widget.session.connectOnline(interactive: true)) {
        if (mounted) {
          toast(context, 'Для поиска друзей нужно подключение к интернету');
        }
        return;
      }
      if (!mounted) return;
      if (widget.session.profile == null) {
        toast(context, 'Войдите, чтобы добавить друга');
        Navigator.popUntil(context, (route) => route.isFirst);
        return;
      }
      final client = widget.session.client;
      if (id == widget.session.profile?['id']) {
        toast(context, 'Это ваш ID');
        return;
      }
      if (send) {
        final data = await client.call('/friends/request', {'id': id});
        if (!mounted) return;
        final status = data['status'] as String? ?? 'sent';
        if (_enteredId == id) {
          setState(() => _result = {...?_result, 'status': status});
        }
        if (status == 'sent') toast(context, 'Запрос отправлен');
        widget.reload();
      } else {
        Json data;
        try {
          data = await client.call('/friends/find', {'id': id});
        } on ApiError catch (error) {
          // Older servers accept friend requests by ID without a lookup route.
          if (error.status != 404) rethrow;
          data = {'status': 'direct'};
        }
        if (mounted && _enteredId == id) {
          setState(() {
            _searchedId = id;
            _result = data;
          });
        }
      }
    } catch (error) {
      if (mounted) toast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final status = result?['status'];
    final rawPlayer = result?['player'];
    final player = rawPlayer is Map ? object(rawPlayer) : null;
    final name = player?['name'] as String?;
    final note = switch (status) {
      'not_found' => 'Игрок с таким ID не найден. Проверьте его онлайн-ID.',
      'friends' => 'Этот игрок уже у вас в друзьях.',
      'incoming' => 'Этот игрок уже отправил вам запрос. Примите его ниже.',
      'sent' => 'Запрос отправлен. Ожидает ответа.',
      'direct' => 'Можно отправить запрос по этому ID.',
      _ => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Field(
          _id,
          'ID пользователя',
          Icons.person_add_alt_1_outlined,
          maxLength: 40,
          onSubmit: _find,
        ),
        const SizedBox(height: 8),
        ActionButton('Найти по ID', _busy ? null : _find),
        if (player != null || note != null) ...[
          const SizedBox(height: 8),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (player != null)
                  Row(
                    children: [
                      Avatar(value: player['avatar'] as String? ?? ''),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          name == null || name.isEmpty
                              ? '${player['login']}'
                              : name,
                        ),
                      ),
                    ],
                  ),
                if (note != null) muted(context, note),
                if (status == 'available' || status == 'direct') ...[
                  const SizedBox(height: 8),
                  ActionButton(
                    _busy ? 'Отправляем…' : 'Отправить запрос',
                    _busy ? null : () => _request(send: true),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
