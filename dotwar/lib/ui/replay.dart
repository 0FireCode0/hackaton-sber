import 'dart:async';

import 'package:dotwar_core/game.dart';
import 'package:flutter/material.dart';

import 'design.dart';
import 'match.dart' show GameBoard;

class ReplayPage extends StatefulWidget {
  const ReplayPage(this.game, {super.key});
  final Game game;

  @override
  State<ReplayPage> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage> {
  static const _interval = Duration(milliseconds: 800);
  late final _replay = GameReplay(widget.game);
  Timer? _timer;

  int get _total => widget.game.moves.length;
  bool get _atEnd => _replay.step == _total;

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _next() {
    if (_atEnd) return;
    setState(() {
      _replay.next();
      if (_atEnd) _stop();
    });
  }

  void _toggleAutoplay() {
    setState(() {
      if (_timer == null) {
        _timer = Timer.periodic(_interval, (_) => _next());
      } else {
        _stop();
      }
    });
  }

  void _restart() {
    setState(() {
      _stop();
      _replay.reset();
    });
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final step = _replay.step;
    final playing = _timer != null;
    final move = step == 0 ? null : game.moves[step - 1];
    final mover = move == null ? null : game.players[move['player'] as int];
    final next = _atEnd ? null : game.players[game.moves[step]['player'] as int];
    final scores = _atEnd ? game.scores2 : (move?['scores2'] as List?)?.cast<int>();
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _stop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Повтор партии')),
        body: PageBody(
          fill: false,
          maxWidth: 620,
          children: [
            const SizedBox(height: 9),
            title('Ходы: $step из $_total', fontSize: 24),
            const SizedBox(height: 8),
            if (move != null)
              muted(context, "$mover · ${move['action']}", center: true),
            muted(
              context,
              next != null
                  ? 'Следующий ход: $next'
                  : _total == 0
                  ? 'Партия завершилась до первого хода.'
                  : 'Итоговая позиция',
              center: true,
            ),
            muted(
              context,
              [
                for (final (i, player) in game.players.indexed)
                  '$player · ${formatArea(scores?[i] ?? 0)} кл²',
              ].join('   '),
              center: true,
              size: 13,
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.icon(
                  onPressed: _atEnd
                      ? null
                      : () {
                          _stop();
                          _next();
                        },
                  icon: const Icon(Icons.skip_next),
                  label: const Text('Следующий ход'),
                ),
                OutlinedButton.icon(
                  onPressed: _atEnd ? null : _toggleAutoplay,
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                  label: Text(playing ? 'Пауза' : 'Автоповтор'),
                ),
                TextButton.icon(
                  onPressed: step == 0 && !playing ? null : _restart,
                  icon: const Icon(Icons.replay),
                  label: const Text('Сначала'),
                ),
              ],
            ),
            if (!_replay.exact) ...[
              const SizedBox(height: 10),
              muted(
                context,
                'В старой записи не сохранились контуры захватов. '
                'Итоговая позиция показана целиком.',
                center: true,
                size: 13,
              ),
            ],
            const SizedBox(height: 12),
            GameBoard(_replay.position),
          ],
        ),
      ),
    );
  }
}
