import 'dart:async';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/lan.dart';
import '../services/session.dart';
import 'design.dart';
import 'desktop.dart';
import 'match.dart';
import 'turn_settings.dart';

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

Future<void> Function(Game, String, String?) _matchRecorder(
  Session session,
  String mode,
) {
  final save = session.captureLocalGameRecorder();
  return (game, id, time) => save({
    'id': id,
    'mode': mode,
    if (time != null) 'time': time,
    'game': game.toJson(),
  });
}

Widget _treasureSwitch(bool value, ValueChanged<bool>? onChanged) =>
    SwitchListTile(
      title: const Text('Сокровища'),
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
    );

class LocalSetup extends StatefulWidget {
  const LocalSetup(this.session, {super.key});
  final Session session;
  @override
  State<LocalSetup> createState() => _LocalSetupState();
}

class _LocalSetupState extends State<LocalSetup> {
  int _size = 10, _level = 1;
  int _turnSeconds = Game.defaultTurnSeconds, _mode = 0;
  final _demoLevels = [1, 2];
  bool _treasures = false;
  bool get _bot => _mode == 1;
  bool get _demo => _mode == 2;
  late final _first = TextEditingController(text: widget.session.label);
  final _second = TextEditingController();
  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _start() {
    String name(TextEditingController field, String fallback) =>
        field.text.trim().isEmpty ? fallback : field.text.trim();
    final players = _demo
        ? ['Бот 1', 'Бот 2']
        : [
            name(_first, 'Игрок 1'),
            _bot ? 'Бот' : name(_second, 'Игрок 2'),
          ];
    final turnSeconds = _demo ? 0 : _turnSeconds;
    final game = _treasures
        ? Game.withTreasures(_size, players, turnSeconds: turnSeconds)
        : Game(_size, players, turnSeconds: turnSeconds);
    final mode = switch (_mode) {
      1 => 'Игра с ботом',
      2 => 'Демонстрация',
      _ => 'На одном устройстве',
    };
    pushPage(
      context,
      MatchPage.local(
        game,
        mode: mode,
        bot: _bot ? _level : null,
        demoLevels: _demo ? _demoLevels : null,
        record: _matchRecorder(widget.session, mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rules = [
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('Вместе')),
          ButtonSegment(value: 1, label: Text('С ботом')),
          ButtonSegment(value: 2, label: Text('Демо')),
        ],
        selected: {_mode},
        showSelectedIcon: false,
        onSelectionChanged: (values) => setState(() => _mode = values.single),
      ),
      const SizedBox(height: 18),
      BoardSize(_size, (value) => setState(() => _size = value)),
      _treasureSwitch(_treasures, (value) => setState(() => _treasures = value)),
      if (!_demo) ...[
        const SizedBox(height: 8),
        TurnTimeField(
          _turnSeconds,
          (value) => setState(() => _turnSeconds = value),
        ),
      ],
    ];
    final players = [
      if (_demo)
        for (var player = 0; player < 2; player++) ...[
          if (player > 0) const SizedBox(height: 8),
          BotDifficultyField(
            'Сложность бота ${player + 1}',
            _demoLevels[player],
            (value) => setState(() => _demoLevels[player] = value),
          ),
        ]
      else ...[
        Field(_first, 'Игрок 1', Icons.person_outline_rounded, maxLength: 16),
        const SizedBox(height: 8),
        if (_bot)
          BotDifficultyField(
            'Сложность',
            _level,
            (value) => setState(() => _level = value),
          )
        else
          Field(
            _second,
            'Имя второго игрока',
            Icons.person_outline_rounded,
            maxLength: 16,
          ),
      ],
    ];
    final start = ActionButton(
      'Начать игру',
      _start,
      icon: Icons.play_arrow_rounded,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('На одном устройстве')),
      body: isDesktopLayout(context)
          ? DesktopBody(
              maxWidth: 1060,
              child: DesktopColumns(
                primary: DesktopCard(
                  label: 'Правила партии',
                  icon: Icons.tune_rounded,
                  child: desktopStack(rules),
                ),
                secondary: DesktopCard(
                  label: 'Игроки',
                  icon: Icons.people_outline_rounded,
                  child: desktopStack([
                    ...players,
                    const SizedBox(height: 18),
                    start,
                  ]),
                ),
              ),
            )
          : PageBody(
              fill: false,
              children: [
                const SizedBox(height: 18),
                ...rules,
                const SizedBox(height: 18),
                ...players,
                const SizedBox(height: 18),
                start,
              ],
            ),
    );
  }
}

class BoardSize extends StatelessWidget {
  const BoardSize(this.value, this.change, {super.key});
  final int value;
  final ValueChanged<int> change;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Размер поля',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            Text(
              '$value × $value',
              style: TextStyle(
                color: Palette.of(context).red,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        Slider(
          value: value.toDouble(),
          min: 4,
          max: 20,
          divisions: 16,
          label: '$value × $value',
          onChanged: (next) => change(next.round()),
        ),
      ],
    ),
  );
}

class LobbyPage extends StatefulWidget {
  const LobbyPage(this.session, {super.key, required this.lan});
  final Session session;
  final bool lan;
  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  final _address = TextEditingController();
  LanHost? _host;
  LanDiscovery? _discovery;
  DotWarClient? _client;
  Timer? _timer;
  bool _busy = false, _fetch = false, _rated = false, _treasures = false;
  int _size = 10;
  int _turnSeconds = Game.defaultTurnSeconds;
  bool _turnClock = false;
  String? _error;
  int _onlineRevision = 0;
  List<Json> _rooms = [];
  String get _mode => widget.lan ? 'Локальная сеть' : 'Через интернет';

  @override
  void initState() {
    super.initState();
    if (widget.lan) {
      _discovery = LanDiscovery();
      unawaited(
        _discovery!.start(() {
          if (mounted) setState(() {});
        }),
      );
    } else {
      widget.session.addListener(_syncOnlineClient);
      _client = _authenticatedClient;
      if (_client != null) unawaited(_refresh());
    }
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) {
        unawaited(_refresh());
        if (widget.lan && _client == null) setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _discovery?.close();
    _address.dispose();
    if (widget.lan) {
      _client?.close();
      unawaited(_host?.close());
    } else {
      widget.session.removeListener(_syncOnlineClient);
    }
    super.dispose();
  }

  List<MapEntry<String, (String name, DateTime time)>> get _live =>
      (_discovery?.servers.entries ??
              const <MapEntry<String, (String, DateTime)>>[])
          .where((e) => DateTime.now().difference(e.value.$2).inSeconds <= 8)
          .toList();

  DotWarClient? get _authenticatedClient =>
      widget.session.online && widget.session.profile != null
      ? widget.session.client
      : null;

  void _syncOnlineClient() {
    final next = _authenticatedClient;
    if (next == _client) return;
    setState(() {
      _client = next;
      _onlineRevision++;
      _rooms = [];
      _turnClock = false;
      _error = null;
    });
    if (next != null) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final client = _client;
    if (client == null || _fetch || !mounted || _busy) return;
    final revision = _onlineRevision;
    _fetch = true;
    try {
      final response = await client.call('/rooms/list');
      if (mounted && revision == _onlineRevision) {
        setState(() {
          _rooms = (response['rooms'] as List).map(object).toList();
          _turnClock = response['turnClock'] == true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && revision == _onlineRevision) {
        setState(() => _error = e.toString());
      }
    } finally {
      _fetch = false;
      if (mounted && revision != _onlineRevision && _client != null) {
        unawaited(_refresh());
      }
    }
  }

  Future<void> _open(Json room) async {
    if (!mounted) return;
    final rated = room['rated'] == true;
    final authority =
        _client?.endpoint?.authority ??
        (_host == null ? null : '${_host!.address}:${_host!.port}');
    final record = widget.lan ? _matchRecorder(widget.session, _mode) : null;
    await pushPage(
      context,
      MatchPage.network(
        room,
        _client,
        mode: rated ? 'Рейтинговая игра' : _mode,
        record: record == null
            ? (_, _, _) => widget.session.refreshProfile()
            : (game, id, time) => record(
                game,
                id.length <= 8 && authority != null ? '$id@$authority' : id,
                time,
              ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.lan && _host == null) {
        _client?.close();
        final host = LanHost(widget.session.label);
        try {
          _client = await host.start();
          _host = host;
        } catch (_) {
          await host.close();
          rethrow;
        }
      }
      if (_client == null) {
        throw const ApiError('Нет подключения к онлайн-игре');
      }
      final room = await _client!.call('/rooms/create', {
        'size': _size,
        'rated': _rated,
        if (_treasures) 'treasures': true,
        if (widget.lan || _turnClock) 'turnSeconds': _turnSeconds,
      });
      if (mounted) setState(() => _busy = false);
      if (mounted && _host != null) {
        final endpoint = '${_host!.address}:${_host!.port}';
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Адрес для друга'),
            content: SelectableText(
              endpoint,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: endpoint)),
                child: const Text('Копировать'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Ждать соперника'),
              ),
            ],
          ),
        );
      }
      await _open(room);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect(String endpoint) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final client = await connectLan(endpoint, widget.session.label);
      if (!mounted) {
        client.close();
        return;
      }
      _client?.close();
      setState(() {
        _client = client;
        _busy = false;
        _address.text = endpoint;
      });
      await _refresh();
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final room = await _client!.call('/rooms/join', {'room': id});
      if (mounted) setState(() => _busy = false);
      await _open(room);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setupOnline() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final connected = await widget.session.connectOnline(interactive: true);
      if (!mounted) return;
      if (!connected) {
        setState(
          () => _error = widget.session.onlineError ?? 'Нет связи с сервером',
        );
        return;
      }
      if (widget.session.profile == null) {
        Navigator.popUntil(context, (route) => route.isFirst);
        return;
      }
      _syncOnlineClient();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktopLayout(context);
    final offline = !widget.lan && _client == null;
    final retry = [
      const SizedBox(height: 35),
      title('Онлайн-игра недоступна', fontSize: 24),
      const SizedBox(height: 16),
      if ((_error ?? widget.session.onlineError) case final String reason) ...[
        muted(context, reason, center: true),
        const SizedBox(height: 12),
      ],
      ActionButton(
        _busy ? 'Подключение…' : 'Подключиться',
        _busy ? null : _setupOnline,
      ),
    ];
    final creation = [
      BoardSize(_size, (size) => setState(() => _size = size)),
      _treasureSwitch(
        _treasures,
        _busy ? null : (value) => setState(() => _treasures = value),
      ),
      const SizedBox(height: 12),
      if (widget.lan || _turnClock)
        TurnTimeField(
          _turnSeconds,
          (value) => setState(() => _turnSeconds = value),
        )
      else
        muted(context, 'Таймер доступен после обновления сервера.', size: 13),
      if (!widget.lan)
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            hoverColor: Colors.transparent,
            title: const Text('Рейтинговая игра'),
            subtitle: const Text('Победа +25 MMR · поражение −25 MMR'),
            value: _rated,
            onChanged: _busy ? null : (value) => setState(() => _rated = value),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      const SizedBox(height: 12),
      ActionButton('Создать комнату', _busy ? null : _create, icon: Icons.add),
      if (_host != null) ...[
        const SizedBox(height: 8),
        muted(context, 'Адрес: ${_host!.address}:${_host!.port}'),
      ],
    ];
    final rooms = [
      if (widget.lan && _host == null) ...[
        for (final entry in _live) ...[
          Panel(
            onTap: _busy ? null : () => _connect(entry.key),
            child: Row(
              children: [
                const Icon(Icons.lan_outlined),
                const SizedBox(width: 12),
                Expanded(child: Text('${entry.value.$1} · ${entry.key}')),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Field(
          _address,
          'IP:порт друга',
          Icons.lan_outlined,
          onSubmit: () => _connect(_address.text),
        ),
        const SizedBox(height: 9),
        ActionButton(
          'Найти комнаты по адресу',
          _busy ? null : () => _connect(_address.text),
          secondary: true,
          height: 47,
        ),
        const SizedBox(height: 13),
      ],
      if (_error != null) muted(context, _error!),
      if (_rooms.isEmpty && _client != null && _error == null)
        muted(context, 'Пока нет доступных комнат.'),
      for (final room in _rooms) ...[
        Panel(
          onTap: _busy ? null : () => _join(room['id'] as String),
          child: Row(
            children: [
              Icon(
                room['rated'] == true
                    ? Icons.emoji_events_outlined
                    : Icons.sports_esports_outlined,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    muted(
                      context,
                      [
                        '${room['size']} × ${room['size']}',
                        room['rated'] == true ? 'Рейтинговая' : 'Обычная',
                        if (room['treasures'] == true) 'Сокровища',
                        room['id'],
                      ].join(' · '),
                      size: 13,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
        const SizedBox(height: 9),
      ],
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_mode),
        actions: [
          IconButton(
            tooltip: 'Обновить список',
            onPressed: _busy ? null : (offline ? _setupOnline : _refresh),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: desktop && !offline
          ? DesktopBody(
              maxWidth: 1100,
              child: DesktopColumns(
                primaryFlex: 2,
                secondaryFlex: 3,
                primary: DesktopCard(
                  label: 'Создать игру',
                  icon: Icons.add_circle_outline_rounded,
                  child: desktopStack(creation),
                ),
                secondary: DesktopCard(
                  label: 'Доступные игры',
                  icon: Icons.meeting_room_outlined,
                  child: desktopStack(rooms),
                ),
              ),
            )
          : PageBody(
              fill: false,
              maxWidth: 560,
              children: offline
                  ? retry
                  : [
                      const SizedBox(height: 8),
                      const Text(
                        'Создать игру',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...creation,
                      const SizedBox(height: 27),
                      const Text(
                        'Доступные игры',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...rooms,
                    ],
            ),
    );
  }
}
