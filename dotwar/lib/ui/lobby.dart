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

MatchRecorder _matchRecorder(Session session, String mode, {String? authority}) {
  final save = session.captureLocalGameRecorder();
  return (game, metadata) {
    final id = metadata.id;
    return save({
      'id': id.length <= 8 && authority != null ? '$id@$authority' : id,
      'mode': mode,
      'time': ?metadata.time,
      'player': ?metadata.player,
      'duration': metadata.duration,
      'opponentId': metadata.opponentId,
      'game': game.toJson(),
    });
  };
}

class _ModePage extends StatelessWidget {
  const _ModePage({
    required this.title,
    required this.description,
    required this.icon,
    required this.rules,
    required this.side,
    this.modes,
    this.footer,
  });

  final String title, description;
  final IconData icon;
  final Widget rules, side;
  final Widget? modes, footer;

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktopLayout(context);
    final sections = [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded, size: 19),
          label: const Text('Режимы игры'),
          style: TextButton.styleFrom(foregroundColor: Palette.of(context).ink),
        ),
      ),
      const SizedBox(height: 8),
      _ModeHeader(title: title, description: description, icon: icon),
      const SizedBox(height: 16),
      if (modes != null) ...[modes!, const SizedBox(height: 16)],
      if (desktop)
        DesktopColumns(
          primary: rules,
          secondary: side,
          primaryFlex: 6,
          secondaryFlex: 5,
        )
      else
        desktopStack([rules, const SizedBox(height: 16), side]),
    ];
    return Scaffold(
      bottomNavigationBar: footer == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.of(context).bg,
                border: Border(
                  top: BorderSide(color: Palette.of(context).line),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                  child: Align(
                    alignment: Alignment.center,
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: footer,
                    ),
                  ),
                ),
              ),
            ),
      body: desktop
          ? DesktopBody(maxWidth: 1192, child: desktopStack(sections))
          : PageBody(top: 4, maxWidth: 560, fill: false, children: sections),
    );
  }
}

class _ModeHeader extends StatelessWidget {
  const _ModeHeader({
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title, description;
  final IconData icon;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 650;
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: modeHeaderGradient),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(wide ? 26 : 17),
                  child: Row(
                    children: [
                      if (wide) ...[
                        _ModeIcon(
                          icon,
                          foreground: const Color(0xffffc0bc),
                          background: const Color(0x26ffb9b2),
                          size: 54,
                        ),
                        const SizedBox(width: 16),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: wide ? 36 : 25,
                                  height: 1.12,
                                  fontWeight: FontWeight.w800,
                                  color: modeHeaderForeground,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              description,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.35,
                                color: Color(0xffedcfcb),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (wide)
                SizedBox(
                  width: constraints.maxWidth * .27,
                  height: 134,
                  child: const TerritoryArtwork(),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _ModeIcon extends StatelessWidget {
  const _ModeIcon(
    this.icon, {
    this.foreground,
    this.background,
    this.size = 38,
  });

  final IconData icon;
  final Color? foreground, background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: background ?? scheme.primaryContainer,
      ),
      child: Icon(icon, color: foreground ?? scheme.onPrimaryContainer),
    );
  }
}

class _RuleSwitch extends StatelessWidget {
  const _RuleSwitch({
    required this.title,
    required this.description,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  final String title, description;
  final IconData icon;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return SwitchListTile(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: muted(context, description, size: 13),
      secondary: _ModeIcon(icon),
      value: value,
      onChanged: onChanged,
      thumbColor: palette.dark
          ? WidgetStateProperty.fromMap({
              WidgetState.disabled: palette.muted,
              WidgetState.selected: Colors.white,
              WidgetState.any: palette.ink,
            })
          : null,
      contentPadding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}

class _MatchRules extends StatelessWidget {
  const _MatchRules({
    required this.size,
    required this.onSizeChanged,
    required this.treasures,
    required this.onTreasuresChanged,
    required this.timing,
  });

  final int size;
  final ValueChanged<int>? onSizeChanged;
  final bool treasures;
  final ValueChanged<bool>? onTreasuresChanged;
  final Widget timing;

  @override
  Widget build(BuildContext context) => desktopStack([
    BoardSize(size, onSizeChanged, preview: true),
    const SizedBox(height: 14),
    timing,
    const SizedBox(height: 6),
    _RuleSwitch(
      title: 'Сокровища',
      description: 'Дают бонус к счёту за захват',
      icon: Icons.diamond_outlined,
      value: treasures,
      onChanged: onTreasuresChanged,
    ),
  ]);
}

class LocalSetup extends StatefulWidget {
  const LocalSetup(this.session, {super.key});
  final Session session;
  @override
  State<LocalSetup> createState() => _LocalSetupState();
}

class _LocalSetupState extends State<LocalSetup> {
  int _size = 10, _level = 1;
  int _turnSeconds = Game.defaultTurnSeconds, _mode = 0;
  int _demoDelay = DemoSpeedField.defaultDelay;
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
        : [name(_first, 'Игрок 1'), _bot ? 'Бот' : name(_second, 'Игрок 2')];
    final game = _treasures
        ? Game.withTreasures(_size, players, turnSeconds: _turnSeconds)
        : Game(_size, players, turnSeconds: _turnSeconds);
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
        demoDelay: _demoDelay,
        record: _matchRecorder(widget.session, mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stacked =
        !isDesktopLayout(context) || isPortraitTabletLayout(context);
    final start = ActionButton(
      'Начать игру',
      _start,
      icon: Icons.play_arrow_rounded,
    );
    return _ModePage(
      title: 'На одном устройстве',
      description: 'Сыграйте вдвоём, бросьте вызов боту или посмотрите демо.',
      icon: Icons.devices_rounded,
      modes: _LocalModes(_mode, (mode) => setState(() => _mode = mode)),
      footer: stacked ? start : null,
      rules: DesktopCard(
        label: 'Правила партии',
        icon: Icons.tune_rounded,
        padding: const EdgeInsets.all(16),
        child: _MatchRules(
          size: _size,
          onSizeChanged: (value) => setState(() => _size = value),
          treasures: _treasures,
          onTreasuresChanged: (value) => setState(() => _treasures = value),
          timing: desktopStack([
            TurnTimeField(
              _turnSeconds,
              (value) => setState(() => _turnSeconds = value),
            ),
            if (_demo) ...[
              const SizedBox(height: 6),
              muted(context, 'Паузы показа не входят во время хода.', size: 13),
              const SizedBox(height: 14),
              DemoSpeedField(
                _demoDelay,
                (value) => setState(() => _demoDelay = value),
              ),
            ],
          ]),
        ),
      ),
      side: DesktopCard(
        label: 'Игроки',
        icon: Icons.people_outline_rounded,
        padding: const EdgeInsets.all(16),
        child: desktopStack([
          KeyedSubtree(
            key: ValueKey(_mode),
            child: desktopStack([
              if (_demo)
                for (var player = 0; player < 2; player++) ...[
                  if (player > 0) const SizedBox(height: 12),
                  BotDifficultyField(
                    'Сложность бота ${player + 1}',
                    _demoLevels[player],
                    (value) => setState(() => _demoLevels[player] = value),
                  ),
                ]
              else ...[
                _nameField(_first, 'Имя первого игрока'),
                const SizedBox(height: 12),
                if (_bot)
                  BotDifficultyField(
                    'Сложность бота',
                    _level,
                    (value) => setState(() => _level = value),
                  )
                else
                  _nameField(_second, 'Имя второго игрока'),
              ],
            ]),
          ),
          if (!stacked) ...[const SizedBox(height: 16), start],
        ]),
      ),
    );
  }

  Widget _nameField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        textCapitalization: TextCapitalization.words,
        inputFormatters: [LengthLimitingTextInputFormatter(16)],
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.person_outline_rounded),
        ),
      );
}

class _LocalModes extends StatelessWidget {
  const _LocalModes(this.selected, this.onSelected);

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = Palette.of(context);
    const modes = [
      ('Вдвоём', Icons.people_outline_rounded),
      ('С ботом', Icons.smart_toy_outlined),
      ('Демо', Icons.slideshow_rounded),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 500;
        final stacked =
            constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
            250;
        final tileWidth = stacked
            ? constraints.maxWidth
            : (constraints.maxWidth - 20) / modes.length;
        return Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final (index, (label, icon)) in modes.indexed)
              SizedBox(
                width: tileWidth,
                child: Semantics(
                  selected: index == selected,
                  child: OutlinedButton(
                    onPressed: () => onSelected(index),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: index == selected
                          ? scheme.onPrimaryContainer
                          : palette.ink,
                      backgroundColor: index == selected
                          ? scheme.primaryContainer
                          : (palette.dark ? palette.tile : Colors.white),
                      side: BorderSide(
                        color: index == selected ? palette.red : palette.line,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 9,
                      ),
                      minimumSize: const Size(0, 52),
                    ),
                    child: Flex(
                      direction: compact && !stacked
                          ? Axis.vertical
                          : Axis.horizontal,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 19),
                        if (compact && !stacked)
                          const SizedBox(height: 3)
                        else
                          const SizedBox(width: 8),
                        Text(label, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class BoardSize extends StatelessWidget {
  const BoardSize(this.value, this.change, {super.key, this.preview = false});

  static const _min = 4, _max = 20;
  final int value;
  final ValueChanged<int>? change;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final dimensions = '$value × $value';
    final decrease = IconButton.outlined(
      tooltip: 'Уменьшить поле',
      onPressed: change != null && value > _min
          ? () => change!(value - 1)
          : null,
      icon: const Icon(Icons.remove_rounded, size: 18),
    );
    final increase = IconButton.outlined(
      tooltip: 'Увеличить поле',
      onPressed: change != null && value < _max
          ? () => change!(value + 1)
          : null,
      icon: const Icon(Icons.add_rounded, size: 18),
    );
    final slider = Semantics(
      label: 'Размер поля',
      child: Slider(
        value: value.toDouble(),
        min: _min.toDouble(),
        max: _max.toDouble(),
        divisions: _max - _min,
        label: dimensions,
        semanticFormatterCallback: (value) =>
            '${value.round()} на ${value.round()}',
        onChanged: change == null ? null : (next) => change!(next.round()),
      ),
    );
    const label = Text(
      'Размер поля',
      style: TextStyle(fontWeight: FontWeight.w700),
    );
    final counter = Text(
      dimensions,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: palette.red,
      ),
    );
    return Panel(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 350;
          final showPreview = preview && constraints.maxWidth >= 235;
          final buttons = Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              decrease,
              Flexible(child: wide ? slider : counter),
              increase,
            ],
          );
          return Row(
            children: [
              if (showPreview) ...[
                Container(
                  width: wide ? 76 : 57,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: ExcludeSemantics(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: CustomPaint(
                        painter: _BoardPreview(value, palette.red),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (wide)
                      Row(
                        children: [
                          const Expanded(child: label),
                          counter,
                        ],
                      )
                    else
                      label,
                    buttons,
                    if (!wide) slider,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BoardPreview extends CustomPainter {
  const _BoardPreview(this.cells, this.color);

  final int cells;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.shortestSide / cells;
    final dots = Paint()..color = color.withValues(alpha: .64);
    for (var row = 0; row <= cells; row++) {
      for (var column = 0; column <= cells; column++) {
        canvas.drawCircle(
          Offset(column * step, row * step),
          (step * .18).clamp(.6, 1.9).toDouble(),
          dots,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BoardPreview oldDelegate) =>
      cells != oldDelegate.cells || color != oldDelegate.color;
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
  DotWarClient? _fetchingClient;
  Timer? _timer;
  bool _busy = false, _rated = false, _treasures = false;
  int _size = 10;
  int _turnSeconds = Game.defaultTurnSeconds;
  bool? _turnClock;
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
      unawaited(_refresh());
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
    if (identical(next, _client)) return;
    setState(() {
      _client = next;
      _fetchingClient = null;
      _onlineRevision++;
      _rooms = [];
      _turnClock = null;
      _error = null;
    });
    if (next != null) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final client = _client;
    if (!mounted || _busy) return;
    if (client == null) {
      if (widget.lan) setState(() {});
      return;
    }
    if (identical(client, _fetchingClient)) return;
    _fetchingClient = client;
    final revision = _onlineRevision;
    bool current() =>
        revision == _onlineRevision && identical(client, _client);
    try {
      final response = await client.call('/rooms/list');
      if (mounted && current()) {
        setState(() {
          _rooms = (response['rooms'] as List).map(object).toList();
          _turnClock = response['turnClock'] == true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && current()) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (revision == _onlineRevision && identical(client, _fetchingClient)) {
        _fetchingClient = null;
      }
    }
  }

  Future<void> _open(Json room) async {
    if (!mounted) return;
    final rated = room['rated'] == true;
    final authority =
        _client?.endpoint?.authority ??
        (_host == null ? null : '${_host!.address}:${_host!.port}');
    await pushPage(
      context,
      MatchPage.network(
        room,
        _client,
        mode: rated ? 'Рейтинговая игра' : _mode,
        record: widget.lan
            ? _matchRecorder(widget.session, _mode, authority: authority)
            : (_, _) => widget.session.refreshProfile(),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _create() async {
    if (_busy || !widget.lan && _turnClock == null) return;
    final settings = {
      'size': _size,
      'rated': _rated,
      if (_treasures) 'treasures': true,
      if (widget.lan || _turnClock == true) 'turnSeconds': _turnSeconds,
    };
    setState(() => _busy = true);
    try {
      if (widget.lan && _host == null) {
        final host = LanHost(widget.session.label);
        DotWarClient client;
        try {
          client = await host.start();
        } catch (_) {
          await host.close();
          rethrow;
        }
        if (!mounted) {
          client.close();
          await host.close();
          return;
        }
        _client?.close();
        _client = client;
        _host = host;
        _rooms = [];
        _turnClock = null;
        _error = null;
      }
      if (_client == null) {
        throw const ApiError('Нет подключения к онлайн-игре');
      }
      final room = await _client!.call('/rooms/create', settings);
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
    endpoint = endpoint.trim();
    if (_busy || endpoint.isEmpty) return;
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
        _rooms = [];
        _turnClock = null;
        _error = null;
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
        setState(() => _error = widget.session.onlineError);
        return;
      }
      if (widget.session.profile == null) {
        Navigator.popUntil(context, (route) => route.isFirst);
        return;
      }
      _syncOnlineClient();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final offline = !widget.lan && _client == null;
    final canSetTime = widget.lan || _turnClock == true;
    final host = _host;
    return _ModePage(
      title: _mode,
      description: widget.lan
          ? 'Играйте на разных устройствах в одной сети.'
          : 'Создайте комнату или присоединитесь к открытой партии.',
      icon: widget.lan ? Icons.lan_outlined : Icons.public_rounded,
      modes: widget.lan ? _lanGuide() : null,
      rules: DesktopCard(
        label: 'Новая комната',
        icon: Icons.add_circle_outline_rounded,
        padding: const EdgeInsets.all(16),
        child: desktopStack([
          _MatchRules(
            size: _size,
            onSizeChanged: _busy
                ? null
                : (size) => setState(() => _size = size),
            treasures: _treasures,
            onTreasuresChanged: _busy
                ? null
                : (value) => setState(() => _treasures = value),
            timing: desktopStack([
              TurnTimeField(
                canSetTime ? _turnSeconds : 0,
                _busy || !canSetTime
                    ? null
                    : (value) => setState(() => _turnSeconds = value),
                key: ValueKey(canSetTime),
              ),
              if (!canSetTime) ...[
                const SizedBox(height: 6),
                muted(context, switch (_turnClock) {
                  false =>
                    'Таймер появится после обновления игрового сервера. '
                        'Пока интернет-комнаты создаются без ограничения.',
                  _ when offline => 'Доступность таймера зависит от сервера.',
                  _ when _error != null =>
                    'Не удалось проверить поддержку таймера.',
                  _ => 'Проверяем поддержку таймера на сервере.',
                }, size: 13),
              ],
            ]),
          ),
          if (!widget.lan) ...[
            const Divider(height: 12),
            _RuleSwitch(
              title: 'Рейтинговая игра',
              description: 'Победа +25 MMR · поражение −25 MMR',
              icon: Icons.emoji_events_outlined,
              value: _rated,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _rated = value),
            ),
          ],
          const SizedBox(height: 12),
          ActionButton(
            'Создать комнату',
            offline || _busy || !widget.lan && _turnClock == null
                ? null
                : _create,
            icon: Icons.add_rounded,
          ),
          if (host != null) ...[
            const SizedBox(height: 12),
            _hostAddress(context, '${host.address}:${host.port}'),
          ],
        ]),
      ),
      side: desktopStack([
        DesktopCard(
          label: 'Доступные игры',
          icon: Icons.meeting_room_outlined,
          padding: const EdgeInsets.all(16),
          action: offline
              ? null
              : IconButton(
                  tooltip: 'Обновить список',
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  visualDensity: VisualDensity.compact,
                ),
          child: _roomList(context, offline),
        ),
        if (widget.lan && host == null) ...[
          const SizedBox(height: 16),
          _directConnection(),
        ],
      ]),
    );
  }

  Widget _roomList(BuildContext context, bool offline) {
    if (offline) {
      return desktopStack([
        _LobbyNotice(
          icon: Icons.cloud_off_outlined,
          title: 'Нет подключения к серверу',
          description:
              _error ??
              widget.session.onlineError ??
              'Подключитесь, чтобы создать комнату или войти в игру.',
        ),
        const SizedBox(height: 14),
        ActionButton(
          _busy ? 'Подключение…' : 'Подключиться',
          _busy ? null : _setupOnline,
          icon: Icons.link_rounded,
        ),
      ]);
    }

    final hosts = [if (widget.lan && _host == null) ..._live];
    final endpoint = _client?.endpoint?.authority;
    return desktopStack([
      if (_error case final error?) ...[
        const Text(
          'Не удалось обновить список',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        muted(context, error, size: 13),
        const SizedBox(height: 12),
      ],
      if (endpoint != null && widget.lan) ...[
        muted(context, 'Комнаты по адресу $endpoint', size: 13),
        const SizedBox(height: 10),
      ],
      if (_rooms.isEmpty &&
          _error == null &&
          (_client != null || hosts.isEmpty))
        if (widget.lan && _client == null)
          const _LobbyNotice(
            icon: Icons.wifi_find_rounded,
            title: 'Игры в сети пока не найдены',
            description:
                'Проверьте, что вы в одной сети, или введите адрес друга.',
          )
        else if (_turnClock == null)
          const _LobbyNotice(
            icon: Icons.sync_rounded,
            title: 'Загружаем комнаты…',
          )
        else
          _LobbyNotice(
            icon: Icons.sports_esports_outlined,
            title: 'Пока нет доступных комнат',
            description: widget.lan
                ? 'Комнаты появятся здесь, когда их создадут.'
                : 'Создайте игру или дождитесь новой комнаты.',
          ),
      for (final (index, room) in _rooms.indexed) ...[
        if (index > 0) const SizedBox(height: 8),
        _roomTile(room),
      ],
      if (hosts.isNotEmpty) ...[
        if (_client != null || _error != null) const SizedBox(height: 14),
        const Text(
          'Найдено в вашей сети',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final (index, entry) in hosts.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          _LobbyTile(
            title: entry.value.$1,
            description: entry.key,
            icon: Icons.lan_outlined,
            onTap: _busy ? null : () => _connect(entry.key),
          ),
        ],
      ],
    ]);
  }

  Widget _roomTile(Json room) {
    final rated = room['rated'] == true;
    final seconds = room['turnSeconds'];
    return _LobbyTile(
      title: room['name'] as String,
      description: [
        '${room['size']} × ${room['size']}',
        if (rated) 'Рейтинговая',
        if (seconds is int)
          seconds == 0 ? 'Без таймера' : turnTimeLabel(seconds),
        if (room['treasures'] == true) 'Сокровища',
        room['id'],
      ].join(' · '),
      icon: rated ? Icons.emoji_events_outlined : Icons.sports_esports_outlined,
      onTap: _busy ? null : () => _join(room['id'] as String),
    );
  }

  Widget _lanGuide() => const DesktopCard(
    label: 'Как играть по локальной сети',
    icon: Icons.info_outline_rounded,
    padding: EdgeInsets.all(16),
    child: Text(
      '1. Подключите оба устройства к одной сети, например к одному Wi‑Fi. '
      'Доступ к интернету не нужен.\n'
      '2. На первом устройстве нажмите «Создать комнату» и не закрывайте игру.\n'
      '3. На втором выберите устройство друга в разделе «Найдено в вашей сети», '
      'а затем откройте комнату. Если устройство не появилось, '
      'введите IP и порт, которые показаны создателю комнаты.',
    ),
  );

  Widget _directConnection() => DesktopCard(
    label: 'Подключение по адресу',
    icon: Icons.lan_outlined,
    padding: const EdgeInsets.all(16),
    child: desktopStack([
      TextField(
        controller: _address,
        enabled: !_busy,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: _connect,
        decoration: const InputDecoration(
          labelText: 'IP и порт друга',
          hintText: '192.168.1.10:8844',
        ),
      ),
      const SizedBox(height: 8),
      ValueListenableBuilder(
        valueListenable: _address,
        builder: (context, value, _) => ActionButton(
          'Найти комнаты по адресу',
          _busy || value.text.trim().isEmpty
              ? null
              : () => _connect(value.text),
          icon: Icons.search_rounded,
          secondary: true,
          height: 44,
        ),
      ),
    ]),
  );

  Widget _hostAddress(BuildContext context, String endpoint) => Panel(
    padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              muted(context, 'Адрес для друга', size: 13),
              SelectableText(endpoint),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Скопировать адрес',
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: endpoint));
            if (context.mounted) toast(context, 'Адрес скопирован');
          },
          icon: const Icon(Icons.copy_rounded),
        ),
      ],
    ),
  );
}

class _LobbyNotice extends StatelessWidget {
  const _LobbyNotice({
    required this.icon,
    required this.title,
    this.description,
  });

  final IconData icon;
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: palette.bg,
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _ModeIcon(icon, size: 44),
          const SizedBox(height: 11),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          if (description case final text?) ...[
            const SizedBox(height: 5),
            muted(context, text, center: true, size: 13),
          ],
        ],
      ),
    );
  }
}

class _LobbyTile extends StatelessWidget {
  const _LobbyTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
  });

  final String title, description;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(12),
    onTap: onTap,
    child: Row(
      children: [
        _ModeIcon(icon),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              muted(context, description, size: 13),
            ],
          ),
        ),
        if (onTap != null) const Icon(Icons.chevron_right_rounded),
      ],
    ),
  );
}
