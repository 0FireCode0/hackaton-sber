import 'dart:async';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/lan.dart';
import '../services/session.dart';
import 'design.dart';
import 'match.dart';

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

Future<void> endpointDialog(BuildContext context, Session session) async {
  final controller = TextEditingController(text: session.endpoint);
  await showDialog<void>(
    context: context,
    builder: (ctx) => _EndpointDialog(session, controller),
  );
  controller.dispose();
}

class _EndpointDialog extends StatefulWidget {
  const _EndpointDialog(this.session, this.controller);
  final Session session;
  final TextEditingController controller;
  @override
  State<_EndpointDialog> createState() => _EndpointDialogState();
}

class _EndpointDialogState extends State<_EndpointDialog> {
  bool busy = false;
  String? error;
  Future<void> connect() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.enableOnline(widget.controller.text);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Сервер онлайн-игры'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Field(
          widget.controller,
          'https://…',
          Icons.link,
          type: TextInputType.url,
        ),
        if (error != null) ...[
          const SizedBox(height: 10),
          Text(error!, style: TextStyle(color: Palette.of(context).red)),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: busy ? null : connect,
        child: Text(busy ? 'Проверяем…' : 'Подключиться'),
      ),
    ],
  );
}

Future<void> recordMatch(
  Session session,
  Game game,
  String id,
  String mode,
) async {
  await session.client.call('/history/local', {
    'id': id,
    'mode': mode,
    'game': game.toJson(),
  });
}

class LocalSetup extends StatefulWidget {
  const LocalSetup(this.session, {super.key});
  final Session session;
  @override
  State<LocalSetup> createState() => _LocalSetupState();
}

class _LocalSetupState extends State<LocalSetup> {
  int _size = 10, _seats = 2, _level = 1;
  bool _bot = false;
  late final _first = TextEditingController(text: widget.session.label);
  final _second = TextEditingController(text: 'Игрок 2'),
      _third = TextEditingController(text: 'Игрок 3');
  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _third.dispose();
    super.dispose();
  }

  void _start() {
    String name(TextEditingController field, String fallback) =>
        field.text.trim().isEmpty ? fallback : field.text.trim();
    final game = Game(_size, [
      name(_first, 'Игрок 1'),
      _bot ? 'Бот' : name(_second, 'Игрок 2'),
      if (!_bot && _seats == 3) name(_third, 'Игрок 3'),
    ]);
    final mode = _bot ? 'Игра с ботом' : 'На одном устройстве';
    pushPage(
      context,
      MatchPage.local(
        game,
        mode: mode,
        bot: _bot ? _level : null,
        record: (game, id) => recordMatch(widget.session, game, id, mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('На одном устройстве')),
    body: PageBody(
      children: [
        const SizedBox(height: 13),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('С друзьями')),
            ButtonSegment(value: true, label: Text('С ботом')),
          ],
          selected: {_bot},
          onSelectionChanged: (values) => setState(() => _bot = values.single),
        ),
        const SizedBox(height: 23),
        BoardSize(_size, (value) => setState(() => _size = value)),
        const SizedBox(height: 19),
        if (_bot) ...[
          const Text(
            'Сложность',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 9),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Лёгкий')),
              ButtonSegment(value: 1, label: Text('Средний')),
              ButtonSegment(value: 2, label: Text('Сложный')),
            ],
            selected: {_level},
            showSelectedIcon: false,
            onSelectionChanged: (values) =>
                setState(() => _level = values.single),
          ),
        ] else ...[
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 2, label: Text('Два игрока')),
              ButtonSegment(value: 3, label: Text('Три игрока')),
            ],
            selected: {_seats},
            onSelectionChanged: (values) =>
                setState(() => _seats = values.single),
          ),
        ],
        const SizedBox(height: 22),
        Field(_first, 'Игрок 1', Icons.person_outline_rounded, maxLength: 16),
        if (!_bot) ...[
          const SizedBox(height: 12),
          Field(
            _second,
            'Игрок 2',
            Icons.person_outline_rounded,
            maxLength: 16,
          ),
        ],
        if (!_bot && _seats == 3) ...[
          const SizedBox(height: 12),
          Field(_third, 'Игрок 3', Icons.person_outline_rounded, maxLength: 16),
        ],
        const Spacer(),
        const SizedBox(height: 22),
        ActionButton('Начать игру', _start, icon: Icons.play_arrow_rounded),
      ],
    ),
  );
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
  bool _busy = false, _fetch = false, _rated = false;
  int _size = 10;
  String? _error;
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
    } else if (widget.session.online) {
      _client = widget.session.client;
      unawaited(_refresh());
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
    }
    super.dispose();
  }

  List<MapEntry<String, (String name, DateTime time)>> get _live =>
      (_discovery?.servers.entries ??
              const <MapEntry<String, (String, DateTime)>>[])
          .where((e) => DateTime.now().difference(e.value.$2).inSeconds <= 8)
          .toList();

  Future<void> _refresh() async {
    if (_client == null || _fetch || !mounted || _busy) return;
    _fetch = true;
    try {
      final response = await _client!.call('/rooms/list');
      if (mounted) {
        setState(() {
          _rooms = (response['rooms'] as List).map(object).toList();
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      _fetch = false;
    }
  }

  Future<void> _open(Json room) async {
    if (!mounted) return;
    await pushPage(
      context,
      MatchPage.network(
        room,
        _client,
        mode: room['rated'] == true ? 'Рейтинговая игра' : _mode,
        record: widget.lan
            ? (game, id) => recordMatch(widget.session, game, id, _mode)
            : (game, id) => widget.session.refreshProfile(),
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
        throw const ApiError('Подключитесь к серверу онлайн-игры');
      }
      final room = await _client!.call('/rooms/create', {
        'size': _size,
        'rated': _rated,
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
    await endpointDialog(context, widget.session);
    if (!mounted || !widget.session.online) return;
    if (widget.session.profile == null) {
      Navigator.popUntil(context, (route) => route.isFirst);
      return;
    }
    setState(() => _client = widget.session.client);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_mode),
      actions: [
        IconButton(
          tooltip: 'Обновить список',
          onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: PageBody(
      fill: false,
      maxWidth: 520,
      children: [
        if (!widget.lan && _client == null) ...[
          const SizedBox(height: 35),
          title('Подключитесь к серверу', fontSize: 24),
          const SizedBox(height: 16),
          ActionButton('Настроить подключение', _setupOnline),
        ] else ...[
          const SizedBox(height: 8),
          const Text(
            'Создать игру',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          BoardSize(_size, (size) => setState(() => _size = size)),
          if (!widget.lan)
            SwitchListTile(
              title: const Text('Рейтинговая игра'),
              subtitle: const Text('Победа +25 MMR · поражение −25 MMR'),
              value: _rated,
              onChanged: (value) => setState(() => _rated = value),
              contentPadding: EdgeInsets.zero,
            ),
          const SizedBox(height: 12),
          ActionButton(
            'Создать комнату',
            _busy ? null : _create,
            icon: Icons.add,
          ),
          if (_host != null) ...[
            const SizedBox(height: 8),
            muted(context, 'Адрес: ${_host!.address}:${_host!.port}'),
          ],
          const SizedBox(height: 27),
          const Text(
            'Доступные игры',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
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
                          '${room['size']} × ${room['size']} · ${room['rated'] == true ? 'Рейтинговая' : 'Обычная'} · ${room['id']}',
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
        ],
      ],
    ),
  );
}
