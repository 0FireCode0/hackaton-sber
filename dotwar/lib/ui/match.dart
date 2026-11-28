import 'dart:async';
import 'dart:math';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';

import 'design.dart';

class MatchPage extends StatefulWidget {
  const MatchPage.local(
    this.initialGame, {
    super.key,
    required this.mode,
    this.bot,
    required this.record,
  }) : room = null,
       remote = null;
  const MatchPage.network(
    this.room,
    this.remote, {
    super.key,
    required this.mode,
    this.record,
  }) : initialGame = null,
       bot = null;
  final Game? initialGame;
  final int? bot;
  final Json? room;
  final DotWarClient? remote;
  final String mode;
  final Future<void> Function(Game game, String id)? record;
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  Game? _game;
  Json? _room;
  Timer? _poll, _botTimer;
  bool _busy = false, _reported = false, _fetching = false;
  String? _networkError;
  final _random = Random();
  late final String _localId =
      'L${DateTime.now().microsecondsSinceEpoch}${_random.nextInt(1000)}';
  bool get _online => widget.remote != null;
  int get _seat => (_room?['player'] as int?) ?? 0;
  bool get _botTurn =>
      widget.bot != null && _game?.active == 1 && _game?.finished == false;
  bool get _myTurn =>
      _game != null && (!_online || _game!.active == _seat) && !_botTurn;

  @override
  void initState() {
    super.initState();
    _room = widget.room;
    _game = widget.initialGame;
    if (_room?['game'] != null) _game = Game.fromJson(object(_room!['game']));
    if (_online) {
      _poll = Timer.periodic(
        const Duration(milliseconds: 800),
        (_) => _refresh(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scheduleBot();
        _saveFinished();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _botTimer?.cancel();
    super.dispose();
  }

  void _applyRoom(Json update) {
    if (!mounted) return;
    setState(() {
      _networkError = null;
      if (update['unchanged'] != true) {
        _room = update;
        if (update['game'] != null) {
          _game = Game.fromJson(object(update['game']));
        }
      }
    });
    _saveFinished();
  }

  Future<void> _refresh() async {
    if (!mounted || _fetching || _busy || _game?.finished == true) return;
    _fetching = true;
    try {
      final previous = _room!['version'];
      final update = await widget.remote!.call('/rooms/state', {
        'room': _room!['id'],
        'version': previous,
      });
      if (mounted && !_busy && _room!['version'] == previous) {
        _applyRoom(update);
      }
    } catch (e) {
      if (mounted && !_busy) setState(() => _networkError = e.toString());
    } finally {
      _fetching = false;
    }
  }

  Future<void> _action(String action, [int? vertex]) async {
    if (_busy ||
        _game?.finished == true ||
        _botTurn && !{'end', 'accept', 'decline'}.contains(action)) {
      return;
    }
    if (_online) {
      setState(() => _busy = true);
      try {
        final result = await widget.remote!.call('/rooms/move', {
          'room': _room!['id'],
          'version': _room!['version'],
          'action': action,
          'vertex': vertex,
        });
        _applyRoom(result);
      } catch (e) {
        if (mounted) toast(context, e);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    try {
      final game = _game!;
      switch (action) {
        case 'tap':
          game.tap(vertex!);
        case 'cancel':
          game.cancel();
        case 'pass':
          game.pass();
        case 'end':
          game.proposeEnd(game.active);
          if (widget.bot != null) game.answerEnd(1 - game.active, true);
        case 'accept':
          game.answerEnd(
            ((game.endRequestedBy ?? 0) + 1) % game.players.length,
            true,
          );
        case 'decline':
          game.answerEnd(
            ((game.endRequestedBy ?? 0) + 1) % game.players.length,
            false,
          );
      }
      setState(() {});
      _scheduleBot();
      _saveFinished();
    } on GameRule catch (e) {
      if (mounted) toast(context, e);
    }
  }

  void _scheduleBot() {
    _botTimer?.cancel();
    if (!_botTurn || _game?.endRequestedBy != null) return;
    _botTimer = Timer(const Duration(milliseconds: 360), () {
      if (!mounted || !_botTurn) return;
      try {
        _game!.playBot(widget.bot!, _random);
        setState(() {});
        _saveFinished();
        _scheduleBot();
      } on GameRule catch (e) {
        toast(context, e);
      }
    });
  }

  void _saveFinished() {
    if (_game?.finished != true || _reported || widget.record == null) return;
    _reported = true;
    unawaited(
      widget.record!(_game!, _room?['id'] as String? ?? _localId).catchError((
        Object e,
      ) {
        if (mounted) toast(context, 'Не удалось сохранить отчёт: $e');
        _reported = false;
      }),
    );
  }

  Future<void> _closeWaiting() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.remote!.call('/rooms/cancel', {'room': _room!['id']});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    final p = Palette.of(context);
    if (game == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ожидание соперника')),
        body: PageBody(
          children: [
            const Spacer(),
            Center(child: Mark(size: 84)),
            const SizedBox(height: 30),
            title('Комната ${_room!['id']}'),
            const SizedBox(height: 15),
            muted(
              context,
              _networkError ?? 'Комната появится в списке доступных игр.',
              center: true,
            ),
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
            const Spacer(),
            ActionButton(
              'Закрыть комнату',
              _busy ? null : _closeWaiting,
              secondary: true,
            ),
          ],
        ),
      );
    }
    final scores = game.scores2;
    final offer = game.endRequestedBy;
    final canAnswer = offer != null && (!_online || offer != _seat);
    final turnLabel = game.finished
        ? 'Партия завершена'
        : _botTurn
        ? 'Бот думает…'
        : _online && _myTurn
        ? 'Ваш ход'
        : 'Ходит ${game.players[game.active]}';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mode),
        actions: [
          if (!game.finished)
            IconButton(
              tooltip: 'Предложить завершить',
              onPressed: _busy || offer != null ? null : () => _action('end'),
              icon: const Icon(Icons.flag_outlined),
            ),
        ],
      ),
      body: PageBody(
        fill: false,
        maxWidth: 696,
        children: [
          Row(
            children: [
              for (var i = 0; i < game.players.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i + 1 < game.players.length ? 8 : 0,
                    ),
                    child: Panel(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.circle, color: p.player(i), size: 10),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  game.players[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${formatArea(scores[i])} кл²',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 11),
          EvaluationBar(game.evaluation),
          const SizedBox(height: 14),
          if (_networkError != null) ...[
            muted(context, _networkError!, center: true),
            const SizedBox(height: 8),
          ],
          Text(
            turnLabel,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          const SizedBox(height: 11),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (MediaQuery.sizeOf(context).height - 280).clamp(
                  235.0,
                  640.0,
                ),
              ),
              child: GameBoard(
                game,
                onTap: _myTurn && !_busy && offer == null && !game.finished
                    ? (vertex) => _action('tap', vertex)
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (game.finished) ...[
            title(
              game.winners.length > 1
                  ? 'Ничья'
                  : 'Победил ${game.players[game.winners.single]}',
              fontSize: 23,
            ),
            const SizedBox(height: 8),
            muted(context, game.finishReason ?? '', center: true),
            if (_room?['rated'] == true && _room?['delta'] != null) ...[
              const SizedBox(height: 6),
              Text(
                'Рейтинг: ${(_room!['delta'] as List)[_seat]} MMR',
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 18),
            ActionButton(
              'Разбор партии',
              () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => ReportPage(game))),
              icon: Icons.analytics_outlined,
            ),
          ] else if (offer != null) ...[
            muted(
              context,
              '${game.players[offer]} предлагает завершить игру',
              center: true,
            ),
            const SizedBox(height: 12),
            if (canAnswer)
              Row(
                children: [
                  Expanded(
                    child: ActionButton(
                      'Отклонить',
                      _busy ? null : () => _action('decline'),
                      secondary: true,
                      height: 46,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ActionButton(
                      'Согласиться',
                      _busy ? null : () => _action('accept'),
                      height: 46,
                    ),
                  ),
                ],
              ),
          ] else ...[
            muted(
              context,
              game.path.isEmpty
                  ? 'Нажмите на свободное пересечение или свою точку'
                  : game.path.length == 1
                  ? 'Выберите соседнюю точку или передайте ход'
                  : 'Замкните стену, вернувшись к первой точке',
              center: true,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ActionButton(
                    'Отменить',
                    _myTurn && !_busy && game.path.isNotEmpty
                        ? () => _action('cancel')
                        : null,
                    icon: Icons.undo,
                    secondary: true,
                    height: 47,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ActionButton(
                    'Передать ход',
                    _myTurn && !_busy && game.placed != null
                        ? () => _action('pass')
                        : null,
                    height: 47,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class GameBoard extends StatelessWidget {
  const GameBoard(this.game, {super.key, this.onTap});
  final Game game;
  final void Function(int index)? onTap;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: DecoratedBox(
        decoration: BoxDecoration(color: Palette.of(context).tile),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final edge = constraints.maxWidth;
            final inset = min(16.0, edge * .055);
            final step = (edge - 2 * inset) / game.size;
            return InteractiveViewer(
              minScale: 1,
              maxScale: 3,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: onTap == null
                    ? null
                    : (details) {
                        final x = ((details.localPosition.dx - inset) / step)
                            .round()
                            .clamp(0, game.size);
                        final y = ((details.localPosition.dy - inset) / step)
                            .round()
                            .clamp(0, game.size);
                        onTap!(y * game.stride + x);
                      },
                child: CustomPaint(
                  size: Size.square(edge),
                  painter: _BoardPainter(game, Palette.of(context), inset),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.game, this.p, this.inset);
  final Game game;
  final Palette p;
  final double inset;
  @override
  void paint(Canvas canvas, Size size) {
    final step = (size.width - inset * 2) / game.size;
    final end = size.width - inset;
    Offset at(int id) =>
        Offset(inset + game.x(id) * step, inset + game.y(id) * step);
    final grid = Paint()
      ..color = p.muted.withValues(alpha: .32)
      ..strokeWidth = .8;
    for (var i = 0; i <= game.size; i++) {
      final t = inset + i * step;
      canvas.drawLine(Offset(inset, t), Offset(end, t), grid);
      canvas.drawLine(Offset(t, inset), Offset(t, end), grid);
    }
    Path shape(List<int> wall) {
      final first = at(wall.first);
      final path = Path()..moveTo(first.dx, first.dy);
      for (final vertex in wall.skip(1)) {
        final offset = at(vertex);
        path.lineTo(offset.dx, offset.dy);
      }
      return path;
    }

    for (final territory in game.territories) {
      final path = shape(territory.wall)..close();
      final color = p.player(territory.player);
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .17));
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = min(4.0, step * .22)
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (var id = 0; id < game.colors.length; id++) {
      final color = game.colors[id];
      if (color != 0) {
        canvas.drawCircle(
          at(id),
          min(5.5, step * .19),
          Paint()..color = p.player(color - 1),
        );
      }
    }
    if (game.path.isNotEmpty) {
      canvas.drawPath(
        shape(game.path),
        Paint()
          ..color = p.player(game.active)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawCircle(
        at(game.path.first),
        min(10, step * .36),
        Paint()
          ..color = p.player(game.active)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) => true;
}

class EvaluationBar extends StatelessWidget {
  const EvaluationBar(this.values, {super.key});
  final List<double> values;
  @override
  Widget build(BuildContext context) => Tooltip(
    message:
        'Оценка позиции: ${values.map((v) => '${(v * 100).round()}%').join(' / ')}',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 9,
        child: Row(
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                flex: max(1, (values[i] * 1000).round()),
                child: ColoredBox(color: Palette.of(context).player(i)),
              ),
          ],
        ),
      ),
    ),
  );
}

class ReportPage extends StatelessWidget {
  const ReportPage(this.game, {super.key});
  final Game game;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Разбор партии')),
    body: PageBody(
      fill: false,
      maxWidth: 620,
      children: [
        const SizedBox(height: 9),
        title(
          game.winners.length > 1
              ? 'Ничья'
              : 'Победил ${game.players[game.winners.single]}',
          fontSize: 24,
        ),
        const SizedBox(height: 8),
        muted(
          context,
          game.players
              .asMap()
              .entries
              .map((p) => '${p.value} · ${formatArea(game.scores2[p.key])} кл²')
              .join('   '),
          center: true,
        ),
        const SizedBox(height: 18),
        GameBoard(game),
        const SizedBox(height: 12),
        EvaluationBar(game.evaluation),
        const SizedBox(height: 20),
        if (game.moves.isEmpty)
          muted(context, 'Партия завершилась до первого хода.'),
        for (final (i, move) in game.moves.indexed) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${i + 1}. ${game.players[move['player'] as int]} · ${move['action']}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      move['quality'] as String,
                      style: TextStyle(
                        fontSize: 12,
                        color: Palette.of(context).red,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                EvaluationBar(
                  (move['evaluation'] as List)
                      .map((v) => (v as num).toDouble())
                      .toList(),
                ),
                if ((move['gained2'] as int) > 0) ...[
                  const SizedBox(height: 7),
                  muted(
                    context,
                    '+${formatArea(move['gained2'] as int)} кл² · захвачено точек: ${move['taken']}',
                    size: 13,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    ),
  );
}
