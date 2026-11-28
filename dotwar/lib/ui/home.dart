import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/session.dart';
import 'auth.dart';
import 'design.dart';
import 'lobby.dart';
import 'match.dart';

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
    await pushPage(context, switch (mode) {
      0 => LocalSetup(session),
      1 => LobbyPage(session, lan: true),
      _ => LobbyPage(session, lan: false),
    });
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 800;
    final compact = MediaQuery.sizeOf(context).height < 700;
    return Scaffold(
      body: PageBody(
        desktopAside: const BrandShowcase(),
        top: headerInset(context),
        children: [
          Brand(
            action: RoundAction(
              Icons.settings_outlined,
              'Настройки',
              () => pushPage(context, SettingsPage(session)),
            ),
          ),
          if (!desktop) ...[
            const Spacer(flex: 2),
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
            const Spacer(flex: 3),
          ] else ...[
            const Spacer(flex: 1),
            Center(child: Mark(size: 120)),
            SizedBox(height: 28),
            title('Твой ход.\nТвоя территория.', fontSize: 36),
            const SizedBox(height: 14),
            muted(
              context,
              'Захватывайте территории и играйте с друзьями',
              center: true,
              size: 17,
            ),
            const SizedBox(height: 10),
            const Spacer(flex: 1),
          ],
          ActionButton(
            'Играть',
            () => _modes(context),
            icon: Icons.play_arrow_rounded,
            height: compact ? 52 : 63,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 56,
                child: ActionButton(
                  'Рейтинговая\nтаблица',
                  () => pushPage(context, RankingPage(session)),
                  icon: Icons.emoji_events_outlined,
                  secondary: true,
                  height: compact ? 52 : 61,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 44,
                child: ActionButton(
                  'Профиль',
                  () => pushPage(context, ProfilePage(session)),
                  icon: Icons.person_outline_rounded,
                  secondary: true,
                  height: compact ? 52 : 61,
                ),
              ),
            ],
          ),
          if (desktop) const Spacer(flex: 1),
        ],
      ),
    );
  }
}

class ModesSheet extends StatelessWidget {
  const ModesSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const modes = [
      (
        Icons.laptop_mac_rounded,
        'На одном устройстве',
        'Играйте вдвоём или втроём\nна этом устройстве',
      ),
      (
        Icons.lan_outlined,
        'По локальной сети',
        'Создайте игру в своей сети\nи подключитесь к ней',
      ),
      (
        Icons.language_rounded,
        'Через интернет',
        'Играйте с друзьями онлайн\nиз любой точки',
      ),
    ];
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
            for (final (i, mode) in modes.indexed) ...[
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
              if (i < modes.length - 1) const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage(this.session, {super.key});
  final Session session;
  Future<void> _confirmLogout(BuildContext context) async {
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
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: PageBody(
        fill: false,
        children: [
          const SizedBox(height: 12),
          Panel(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Тёмная тема'),
              value: session.dark,
              onChanged: (_) => session.toggleTheme(),
            ),
          ),
          const SizedBox(height: 23),
          ActionButton(
            'Выйти из аккаунта',
            () => _confirmLogout(context),
            secondary: true,
            icon: Icons.logout_rounded,
            isDestructive: true,
          ),
        ],
      ),
    ),
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final profile = session.profile ?? {};
      return Scaffold(
        appBar: AppBar(
          title: const Text('Профиль'),
          actions: [
            IconButton(
              onPressed: () => pushPage(context, ProfileForm(session)),
              tooltip: 'Изменить профиль',
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        body: PageBody(
          fill: false,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Avatar(
                value: profile['avatar'] as String? ?? '',
                size: 98,
              ),
            ),
            const SizedBox(height: 18),
            title(session.label),
            const SizedBox(height: 12),
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: '${profile['id']}'),
                  );
                  if (context.mounted) toast(context, 'ID скопирован');
                },
                icon: const Icon(Icons.copy, size: 17),
                label: Text('ID: ${profile['id']}'),
              ),
            ),
            const SizedBox(height: 13),
            Panel(
              child: Row(
                children: [
                  const Icon(Icons.emoji_events_outlined, size: 30),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${profile['rank']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          '${profile['mmr']} MMR${profile['place'] == null ? '' : ' · Топ ${profile['place']}'}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 17),
            ActionButton(
              'Друзья',
              () => pushPage(context, FriendsPage(session)),
              icon: Icons.group_outlined,
              secondary: true,
            ),
            const SizedBox(height: 10),
            ActionButton(
              'История игр',
              () => pushPage(context, HistoryPage(session)),
              icon: Icons.history_rounded,
              secondary: true,
            ),
          ],
        ),
      );
    },
  );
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

class RankingPage extends StatelessWidget {
  const RankingPage(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Рейтинговая таблица')),
    body: _LoadList(() => session.client.call('/rating'), (
      context,
      data,
      reload,
    ) {
      final players = (data['players'] as List).map(object).toList();
      return [
        const SizedBox(height: 10),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Топ 100',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'Обновить',
              onPressed: reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (!session.online) muted(context, 'Локальные профили'),
        const SizedBox(height: 10),
        for (final player in players) ...[
          Panel(
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Text(
                    '${player['place']}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Avatar(value: player['avatar'] as String? ?? '', size: 37),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${player['name']}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      muted(context, '${player['rank']}', size: 12),
                    ],
                  ),
                ),
                Text(
                  '${player['mmr']} MMR',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ];
    }),
  );
}

class HistoryPage extends StatelessWidget {
  const HistoryPage(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('История игр')),
    body: _LoadList(session.loadHistory, (context, data, reload) {
      final history = (data['history'] as List).map(object).toList();
      return [
        const SizedBox(height: 10),
        if (data['notice'] case final String notice)
          Row(
            children: [
              Expanded(child: muted(context, notice)),
              IconButton(
                tooltip: 'Обновить',
                onPressed: reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        if (history.isEmpty)
          muted(context, 'Здесь появятся завершённые партии.'),
        for (final record in history) ...[
          Builder(
            builder: (_) {
              final game = Game.fromJson(object(record['game']));
              final winners = game.winners;
              final outcome = winners.length == 1
                  ? 'Победил ${game.players[winners.single]}'
                  : 'Ничья';
              final areas = game.scores2.map(formatArea).join(' / ');
              final rated = record['rated'] == true;
              final status = rated ? 'Рейтинговая' : 'Обычная';
              final mode = record['mode'];
              final details = [
                status,
                if (mode != status) mode,
                game.treasures.isEmpty ? 'Классика' : 'Сокровища',
              ].join(' · ');
              return Panel(
                onTap: () => pushPage(context, ReportPage(game)),
                child: Row(
                  children: [
                    Icon(
                      rated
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
                          muted(context, '$outcome · $areas кл²', size: 13),
                          muted(context, details, size: 13),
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

class FriendsPage extends StatelessWidget {
  const FriendsPage(this.session, {super.key});
  final Session session;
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
      var treasures = false;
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Друзья')),
    body: _LoadList(
      () async {
        try {
          return await session.client.call('/friends');
        } on ApiError catch (error) {
          return {
            'friends': [],
            'pending': [],
            'invites': [],
            'notice': error.message,
          };
        }
      },
      (context, data, reload) {
        final friends = (data['friends'] as List).map(object),
            pending = (data['pending'] as List).map(object),
            invites = (data['invites'] as List).map(object);
        Widget group(String text) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 9),
          child: Text(
            text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        );
        return [
          const SizedBox(height: 10),
          _FriendIdForm(session, reload),
          if (data['notice'] case final String notice) ...[
            const SizedBox(height: 8),
            muted(context, notice),
          ],
          if (invites.isNotEmpty) group('Приглашения в игру'),
          for (final invite in invites) ...[
            Panel(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      invite['treasures'] == true
                          ? '${invite['name']} приглашает в игру с сокровищами'
                          : '${invite['name']} приглашает в игру',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Принять',
                    onPressed: () =>
                        _play(context, reload, id: invite['room'] as String),
                    icon: const Icon(Icons.check),
                  ),
                  IconButton(
                    tooltip: 'Отклонить',
                    onPressed: () => _call(context, '/friends/invite/decline', {
                      'room': invite['room'],
                    }, reload),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (pending.isNotEmpty) group('Запросы в друзья'),
          for (final player in pending) ...[
            Panel(
              child: Row(
                children: [
                  Avatar(value: player['avatar'] as String? ?? ''),
                  const SizedBox(width: 9),
                  Expanded(child: Text('${player['name']}')),
                  for (final accept in [true, false])
                    IconButton(
                      tooltip: accept ? 'Принять' : 'Отклонить',
                      onPressed: () => _call(context, '/friends/answer', {
                        'id': player['id'],
                        'accept': accept,
                      }, reload),
                      icon: Icon(accept ? Icons.check : Icons.close),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          group('Ваши друзья'),
          if (friends.isEmpty) muted(context, 'Список друзей пока пуст.'),
          for (final friend in friends) ...[
            Panel(
              child: Row(
                children: [
                  Avatar(value: friend['avatar'] as String? ?? ''),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${friend['name']}'),
                        muted(context, 'ID ${friend['id']}', size: 12),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Пригласить в игру',
                    onPressed: () =>
                        _play(context, reload, friend: friend['id'] as String),
                    icon: const Icon(Icons.sports_esports_outlined),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ];
      },
    ),
  );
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
      if (mounted) {
        _id.clear();
        toast(context, 'Запрос отправлен');
        widget.reload();
      }
    } catch (error) {
      if (mounted) toast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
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
      Row(
        children: [
          Expanded(
            child: ActionButton(
              _busy ? 'Отправляем…' : 'Добавить по ID',
              _busy ? null : _send,
            ),
          ),
          IconButton(
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh),
            onPressed: widget.reload,
          ),
        ],
      ),
    ],
  );
}
