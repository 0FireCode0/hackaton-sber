import 'dart:async';
import 'dart:math';

import 'package:dotwar_core/client.dart';
import 'package:dotwar_core/game.dart';
import 'package:dotwar_core/server.dart';
import 'package:flutter/material.dart';

import 'design.dart';
import 'desktop.dart';
import 'replay.dart';
import 'turn_settings.dart';

typedef MatchRecorder = Future<void> Function(
  Game game,
  ({
    String id,
    String? time,
    int? player,
    int? duration,
    String? opponentId,
  }) metadata,
);

class MatchPage extends StatefulWidget {
  const MatchPage.local(
    this.initialGame, {
    super.key,
    required this.mode,
    this.bot,
    this.demoLevels,
    this.demoDelay = DemoSpeedField.defaultDelay,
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
       bot = null,
       demoLevels = null,
       demoDelay = DemoSpeedField.defaultDelay;
  final Game? initialGame;
  final int? bot;
  final List<int>? demoLevels;
  final int demoDelay;
  final Json? room;
  final DotWarClient? remote;
  final String mode;
  final MatchRecorder? record;
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  Game? _game;
  Json? _room;
  Stopwatch? _localMatchClock;
  Timer? _poll, _botTimer, _clockTimer, _demoTimer;
  bool _busy = false, _reported = false, _fetching = false;
  Future<bool>? _reportTask;
  int? _secondsLeft;
  int _serverTimeOffset = 0;
  late int? _botLevel = widget.bot;
  late final _demoLevels = List<int>.of(widget.demoLevels!);
  final _demoFrames = <Game>[];
  int _demoIndex = 0;
  late int _demoDelay = widget.demoDelay;
  bool _demoAuto = false;
  Object? _demoRequest;
  String? _networkError;
  final _random = Random();
  late final String _localId =
      'L${DateTime.now().microsecondsSinceEpoch}${_random.nextInt(1000)}';
  bool get _online => widget.remote != null;
  bool get _demo => widget.demoLevels != null;
  int get _seat => (_room?['player'] as int?) ?? 0;
  bool get _botTurn =>
      _botLevel != null && _game?.active == 1 && _game?.finished == false;
  bool get _myTurn =>
      !_demo &&
      _game != null &&
      (!_online || _game!.active == _seat) &&
      !_botTurn;

  @override
  void initState() {
    super.initState();
    _room = widget.room;
    _game = widget.initialGame;
    if (_room?['game'] != null) _game = Game.fromJson(object(_room!['game']));
    if (!_online && widget.record != null) {
      _localMatchClock = Stopwatch()..start();
    }
    _syncServerTime(_room);
    _secondsLeft = _game?.secondsRemaining(_clockNow);
    if (_online || (_game?.turnSeconds ?? 0) > 0) {
      _clockTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _tickClock(),
      );
    }
    if (_demo) {
      _demoFrames.add(_demoSnapshot());
      _demoAuto = _canAdvanceDemo;
    }
    if (_online) {
      _poll = Timer.periodic(
        const Duration(milliseconds: 800),
        (_) => _refresh(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_demo && _demoAuto) {
        unawaited(_advanceDemo());
      } else {
        _scheduleBot();
        _saveFinished();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _botTimer?.cancel();
    _clockTimer?.cancel();
    _demoTimer?.cancel();
    super.dispose();
  }

  void _applyRoom(Json update) {
    if (!mounted) return;
    final unchanged = update['unchanged'] == true;
    if (unchanged && _networkError == null) return;
    setState(() {
      _networkError = null;
      if (!unchanged) {
        _room = update;
        if (update['game'] != null) {
          _game = Game.fromJson(object(update['game']));
        }
        _syncServerTime(update);
        _secondsLeft = _game?.secondsRemaining(_clockNow);
      }
    });
    _saveFinished();
  }

  DateTime get _clockNow =>
      DateTime.now().add(Duration(milliseconds: _serverTimeOffset));

  void _syncServerTime(Json? room) {
    if (room?['serverTime'] case final int serverTime) {
      _serverTimeOffset = serverTime - DateTime.now().millisecondsSinceEpoch;
    }
  }

  bool _tickClock([DateTime? at]) {
    final game = _game;
    if (game == null || _demo && _demoRequest == null) return false;
    final now = at ?? _clockNow;
    final expired = !_online && game.expireTurn(now);
    if (expired && _demo) {
      _showNextDemoFrame(generate: true);
      return true;
    }
    final seconds = game.secondsRemaining(now);
    if (expired || _secondsLeft != seconds) {
      setState(() => _secondsLeft = seconds);
    }
    if (expired) {
      _scheduleBot();
      _saveFinished();
    }
    return expired;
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
      final message = e.toString();
      if (mounted && !_busy && _networkError != message) {
        setState(() => _networkError = message);
      }
    } finally {
      _fetching = false;
    }
  }

  Future<void> _action(String action, [int? vertex]) async {
    if (_demo ||
        _busy ||
        _game?.finished == true ||
        !_myTurn && !{'end', 'accept', 'decline'}.contains(action)) {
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
      if (_tickClock()) return;
      switch (action) {
        case 'tap':
          game.tap(vertex!);
        case 'pass':
          game.pass();
        case 'end':
          game.proposeEnd(game.active);
          if (_botLevel != null) game.answerEnd(1 - game.active, true);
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
      setState(() => _secondsLeft = game.secondsRemaining(_clockNow));
      _scheduleBot();
      _saveFinished();
    } on GameRule catch (e) {
      if (mounted) toast(context, e);
    }
  }

  void _changeBotDifficulty(int player, int level) {
    final game = _game!;
    if (game.finished) return;
    if (_demo) {
      if (level == _demoLevels[player]) return;
      final restart = _demoRequest != null && game.active == player;
      setState(() {
        _demoLevels[player] = level;
        if (restart) _demoRequest = null;
      });
      if (restart) unawaited(_advanceDemo(keepDeadline: true));
    } else if (level != _botLevel) {
      setState(() => _botLevel = level);
      _scheduleBot();
    }
  }

  void _scheduleBot() {
    _botTimer?.cancel();
    final game = _game;
    final level = _botLevel;
    if (game == null ||
        level == null ||
        !_botTurn ||
        game.endRequestedBy != null) {
      return;
    }
    final turn = game.moves.length;
    late final Timer timer;
    bool stillBotTurn() =>
        mounted &&
        identical(_botTimer, timer) &&
        _botTurn &&
        identical(_game, game) &&
        game.moves.length == turn &&
        game.endRequestedBy == null;
    int? remaining() {
      final deadline = game.turnDeadline;
      return deadline == null
          ? null
          : deadline - _clockNow.millisecondsSinceEpoch;
    }

    final beforeStart = remaining();
    final delay = beforeStart == null
        ? 360
        : min(360, max(0, beforeStart - 350));
    _botTimer = timer = Timer(Duration(milliseconds: delay), () async {
      if (!stillBotTurn() || _tickClock()) return;
      try {
        if (level < 2) {
          game.playBot(level, _random, player: 1);
        } else {
          final left = remaining();
          final budget = Duration(
            milliseconds: left == null ? 2000 : (left - 250).clamp(0, 2000),
          );
          final move = await game.planHardBot(budget: budget);
          if (!stillBotTurn() || _tickClock()) return;
          game.applyBotMove(move, player: 1);
        }
      } on GameRule catch (error) {
        if (stillBotTurn()) toast(context, error);
        return;
      }
      setState(() => _secondsLeft = game.secondsRemaining(_clockNow));
      _saveFinished();
      _scheduleBot();
    });
  }

  Future<bool> _saveFinished() async {
    if (_game?.finished != true || _reported || widget.record == null) {
      return true;
    }
    return _reportTask ??= _writeReport();
  }

  Future<bool> _writeReport() async {
    try {
      final id =
          _room?['archiveId'] as String? ?? _room?['id'] as String? ?? _localId;
      _localMatchClock?.stop();
      final roomPlayer = _room?['player'] as int?;
      final player = _demo ? null : (_online ? roomPlayer : 0);
      final opponentId = switch (player) {
        0 => _room?['guest'] as String?,
        1 => _room?['host'] as String?,
        _ => null,
      };
      await widget.record!(_game!, (
        id: id,
        time: _room?['finishedAt'] as String?,
        player: player,
        duration: _online
            ? (_room?['duration'] as int?)
            : _localMatchClock?.elapsed.inSeconds,
        opponentId: opponentId,
      ));
      _reported = true;
      return true;
    } catch (e) {
      if (mounted) toast(context, 'Не удалось сохранить отчёт: $e');
      return false;
    } finally {
      _reportTask = null;
    }
  }

  Game _demoSnapshot() {
    final game = _game!;
    // Move records are append-only. Reuse them instead of copying every map.
    return Game.fromJson({...game.toJson(), 'moves': const []})
      ..moves.addAll(game.moves);
  }

  bool get _canAdvanceDemo =>
      _demoIndex < _demoFrames.length - 1 || !_game!.finished;

  Future<void> _advanceDemo({bool keepDeadline = false}) async {
    if (_busy || _demoRequest != null || !_canAdvanceDemo) return;
    final game = _game!;
    final generate = _demoIndex == _demoFrames.length - 1;
    if (generate) {
      // Count only the time spent on the next move, not the playback delay.
      final now = game.turnSeconds > 0 ? _clockNow : null;
      if (now != null) {
        if (!keepDeadline) game.restartClock(now);
        if (game.expireTurn(now)) {
          _showNextDemoFrame(generate: true);
          return;
        }
      }
      final player = game.active;
      final level = _demoLevels[player];
      final request = level < 2 ? null : Object();
      try {
        if (request == null) {
          game.playBot(level, _random, player: player);
        } else {
          setState(() {
            _demoRequest = request;
            _secondsLeft = now == null ? null : game.secondsRemaining(now);
          });
          final budgetMs = now == null
              ? 2000
              : min(2000, game.turnDeadline! - now.millisecondsSinceEpoch);
          final move = await game.planHardBot(
            budget: Duration(milliseconds: budgetMs),
          );
          if (!mounted || _demoRequest != request || _tickClock()) return;
          game.applyBotMove(move, player: player);
        }
      } on GameRule catch (error) {
        if (mounted && _demoRequest == request) {
          setState(() {
            _demoRequest = null;
            _demoAuto = false;
          });
          toast(context, error);
        }
        return;
      }
    }
    _showNextDemoFrame(generate: generate);
  }

  void _showNextDemoFrame({required bool generate}) {
    setState(() {
      _demoRequest = null;
      if (generate) _demoFrames.add(_demoSnapshot());
      _demoIndex++;
      if (!_canAdvanceDemo) _demoAuto = false;
    });
    _scheduleDemo();
    _saveFinished();
  }

  void _stepDemo(int direction) {
    if (direction < 0) {
      if (_demoIndex > 0) _seekDemo(_demoIndex - 1);
      return;
    }
    if (_demoRequest != null) return;
    _demoTimer?.cancel();
    setState(() => _demoAuto = false);
    unawaited(_advanceDemo());
  }

  void _seekDemo(int index) {
    setState(() {
      _demoAuto = false;
      _demoRequest = null;
      _demoIndex = index;
    });
    _scheduleDemo();
  }

  void _toggleDemoPlayback() {
    setState(() {
      _demoAuto = !_demoAuto;
      if (!_demoAuto) _demoRequest = null;
    });
    _scheduleDemo();
  }

  void _scheduleDemo() {
    _demoTimer?.cancel();
    if (!_demoAuto || _demoRequest != null || !_canAdvanceDemo) return;
    _demoTimer = Timer(Duration(milliseconds: _demoDelay), () {
      if (mounted) unawaited(_advanceDemo());
    });
  }

  Future<void> _demoSettings() async {
    _demoTimer?.cancel();
    if (_demoRequest != null) setState(() => _demoRequest = null);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Настройки демо'),
        content: DemoSpeedField(_demoDelay, (delay) => _demoDelay = delay),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Готово'),
          ),
        ],
      ),
    );
    if (mounted) _scheduleDemo();
  }

  Future<void> _finishDemo({bool leave = false}) async {
    if (_busy) return;
    _demoTimer?.cancel();
    setState(() {
      _busy = true;
      _demoAuto = false;
      _demoRequest = null;
      _game!.finishDemo();
      _demoFrames.last = _demoSnapshot();
      if (!leave) _demoIndex = _demoFrames.length - 1;
    });
    final saved = await _saveFinished();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!leave) return;
    if (saved) {
      Navigator.pop(context);
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Выйти без сохранения демо?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Остаться'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context);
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
    final game = _demo ? _demoFrames[_demoIndex] : _game;
    final p = Palette.of(context);
    const header = SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: modeHeaderGradient),
      ),
    );
    if (game == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Ожидание соперника'),
          backgroundColor: modeHeaderGradient.colors.first,
          foregroundColor: modeHeaderForeground,
          flexibleSpace: header,
        ),
        body: PageBody(
          children: [
            const Spacer(),
            Center(child: Mark(size: 84)),
            const SizedBox(height: 30),
            title('Комната ${_room!['id']}'),
            const SizedBox(height: 15),
            if (_room?['treasures'] == true) ...[
              muted(context, 'Игра с кладами', center: true),
              const SizedBox(height: 6),
            ],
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
    final canPlay =
        _myTurn &&
        !_busy &&
        offer == null &&
        !game.finished &&
        _secondsLeft != 0;
    final preview = canPlay ? game.closablePath : null;
    final turnLabel = game.finished
        ? 'Партия завершена'
        : _botTurn
        ? 'Бот думает…'
        : _online && _myTurn
        ? 'Ваш ход'
        : 'Ходит ${game.players[game.active]}';
    var secondsLeft = _secondsLeft;
    if (_demo && _demoRequest == null) {
      secondsLeft = !game.finished &&
              _demoIndex == _demoFrames.length - 1 &&
              game.turnSeconds > 0
          ? game.turnSeconds
          : null;
    }
    final board = GameBoard(
      game,
      preview: preview,
      highlightLastMove: true,
      onTap: canPlay ? (vertex) => _action('tap', vertex) : null,
    );

    Widget scoresPanel(bool desktop, {bool compact = false}) {
      final theme = Theme.of(context);
      Widget score(int i) {
        final color = p.player(i);
        final active = !game.finished && game.active == i;
        final level = _game!.finished
            ? null
            : _demo
            ? _demoLevels[i]
            : i == 1
            ? _botLevel
            : null;
        final header = Row(
          children: [
            Icon(Icons.circle, color: color, size: desktop ? 13 : 9),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                game.players[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              formatArea(scores[i]),
              style: TextStyle(
                color: color,
                fontSize: desktop ? 21 : 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 3),
            muted(context, 'кл²', size: 11),
          ],
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            color: active ? color.withValues(alpha: .085) : p.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? color.withValues(alpha: .46) : p.line,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 12 : 8,
              vertical: desktop && !compact ? 11 : 7,
            ),
            child: level == null
                ? header
                : Column(
                    children: [
                      header,
                      const SizedBox(height: 6),
                      Theme(
                        data: theme.copyWith(
                          inputDecorationTheme: theme.inputDecorationTheme
                              .copyWith(
                                isDense: true,
                                contentPadding: const EdgeInsets.all(8),
                              ),
                        ),
                        child: BotDifficultyField(
                          'Сложность',
                          level,
                          (value) => _changeBotDifficulty(i, value),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      }

      final turnColor = game.finished ? p.ink : p.player(game.active);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (desktop || game.players.length > 2)
            for (var i = 0; i < game.players.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: score(i),
              )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < game.players.length; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Expanded(child: score(i)),
                ],
              ],
            ),
          SizedBox(height: desktop ? 6 : 5),
          if (desktop && !compact)
            Align(
              alignment: Alignment.centerLeft,
              child: muted(context, 'Оценка позиции', size: 12),
            ),
          if (desktop && !compact) const SizedBox(height: 5),
          EvaluationBar(game.evaluation),
          SizedBox(height: desktop ? 13 : 6),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: turnColor.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  child: Text(
                    turnLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: turnColor,
                      fontWeight: FontWeight.w800,
                      fontSize: desktop ? 16 : 14,
                    ),
                  ),
                ),
              ),
              if (secondsLeft case final int seconds)
                Tooltip(
                  message: 'Осталось времени на ход',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 16,
                        color: seconds <= 5 ? p.red : p.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$seconds сек.',
                        style: TextStyle(
                          color: seconds <= 5 ? p.red : p.muted,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (game.treasures.isNotEmpty)
            muted(
              context,
              'Клад: 5 кл² · половина: 2 кл²',
              center: true,
              size: 12,
            ),
          if (game.bonusTurn && !game.finished)
            Text(
              'Дополнительный ход',
              style: TextStyle(color: p.red, fontWeight: FontWeight.w700),
            ),
          if (_networkError != null)
            Text(
              _networkError!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
        ],
      );
    }

    Widget controls({bool desktop = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (game.finished) ...[
          title(
            game.winners.length > 1
                ? 'Ничья'
                : 'Победил ${game.players[game.winners.single]}',
            fontSize: 21,
          ),
          muted(context, game.finishReason ?? '', center: true, size: 13),
          if (_room?['rated'] == true && _room?['delta'] != null)
            Text(
              'Рейтинг: ${(_room!['delta'] as List)[_seat]} MMR',
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 8),
          ActionButton(
            'Разбор партии',
            () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => ReportPage(game))),
            icon: Icons.analytics_outlined,
            height: 46,
          ),
        ] else if (offer != null) ...[
          muted(
            context,
            '${game.players[offer]} предлагает завершить игру',
            center: true,
            size: 13,
          ),
          const SizedBox(height: 7),
          if (canAnswer)
            Row(
              children: [
                Expanded(
                  child: ActionButton(
                    'Отклонить',
                    _busy ? null : () => _action('decline'),
                    secondary: true,
                    height: 44,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: ActionButton(
                    'Согласиться',
                    _busy ? null : () => _action('accept'),
                    height: 44,
                  ),
                ),
              ],
            ),
        ] else ...[
          Text(
            preview != null
                ? 'Контур готов. Нажмите на первую точку или передайте ход.'
                : game.path.length > 1
                ? 'Соедините соседние точки и вернитесь к началу.'
                : game.placed != null
                ? 'Можно перенести точку на другое свободное пересечение.'
                : 'Поставьте точку или начните стену со своей точки.',
            textAlign: TextAlign.center,
            maxLines: desktop ? null : 2,
            overflow: desktop ? null : TextOverflow.ellipsis,
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          const SizedBox(height: 7),
          ActionButton(
            'Передать ход',
            canPlay &&
                    (game.placed != null || preview != null || game.bonusTurn)
                ? () => _action('pass')
                : null,
            height: 48,
          ),
        ],
      ],
    );

    final canToggleDemo = _demo && !_busy && _canAdvanceDemo;
    final playbackLabel = _demoAuto ? 'Пауза' : 'Автопоказ';
    final playbackIcon = _demoAuto
        ? Icons.pause_rounded
        : Icons.play_arrow_rounded;
    final finishDemo = _demo && !_busy && !_game!.finished ? _finishDemo : null;

    Widget demoControls({bool desktop = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Ход $_demoIndex из ${_demoFrames.length - 1}',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
        ),
        if (desktop && _demoFrames.length > 1)
          Semantics(
            label: 'Лента ходов',
            child: Slider(
              min: 0,
              max: (_demoFrames.length - 1).toDouble(),
              value: _demoIndex.toDouble(),
              divisions: _demoFrames.length - 1,
              label: 'Ход $_demoIndex',
              semanticFormatterCallback: (value) => 'Ход ${value.round()}',
              onChanged: _busy ? null : (value) => _seekDemo(value.round()),
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: ActionButton(
                'Ход назад',
                _busy || _demoIndex == 0 ? null : () => _stepDemo(-1),
                secondary: true,
                height: 44,
              ),
            ),
            if (desktop)
              const SizedBox(width: 8)
            else ...[
              const SizedBox(width: 5),
              IconButton.filledTonal(
                tooltip: playbackLabel,
                onPressed: canToggleDemo ? _toggleDemoPlayback : null,
                icon: Icon(playbackIcon),
              ),
              const SizedBox(width: 5),
            ],
            Expanded(
              child: ActionButton(
                'Ход вперёд',
                _busy || _demoRequest != null || !_canAdvanceDemo
                    ? null
                    : () => _stepDemo(1),
                height: 44,
              ),
            ),
          ],
        ),
        if (desktop && !game.finished) ...[
          const SizedBox(height: 8),
          Tooltip(
            message: playbackLabel,
            child: ActionButton(
              playbackLabel,
              canToggleDemo ? _toggleDemoPlayback : null,
              icon: playbackIcon,
              secondary: true,
              height: 44,
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Tooltip(
                message: 'Настройки демо',
                child: TextButton.icon(
                  onPressed: _busy ? null : _demoSettings,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Настройки'),
                ),
              ),
              Tooltip(
                message: 'Завершить демо',
                child: TextButton.icon(
                  onPressed: finishDemo,
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('Завершить'),
                ),
              ),
            ],
          ),
        ],
        if (game.finished)
          TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => ReportPage(game))),
            child: const Text('Разбор партии'),
          ),
      ],
    );

    Widget boardCard(Widget field) => DesktopCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.grid_on_rounded, color: p.red, size: 19),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Игровое поле',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: p.tile,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: muted(context, '${game.size} × ${game.size}', size: 13),
              ),
            ],
          ),
          const SizedBox(height: 14),
          field,
        ],
      ),
    );

    Widget matchPanels({required bool portrait}) {
      final compact = MediaQuery.sizeOf(context).height < 720;
      final padding = EdgeInsets.all(compact ? 16 : 20);
      final scores = DesktopCard(
        label: 'Счёт партии',
        icon: Icons.scoreboard_outlined,
        padding: padding,
        child: scoresPanel(true, compact: compact),
      );
      final actions = DesktopCard(
        label: game.finished
            ? 'Результат'
            : _demo
            ? 'Управление демо'
            : 'Действия',
        icon: game.finished
            ? Icons.emoji_events_outlined
            : _demo
            ? Icons.slideshow_rounded
            : Icons.touch_app_outlined,
        padding: padding,
        child: _demo ? demoControls(desktop: true) : controls(desktop: true),
      );
      return portrait
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: scores),
                const SizedBox(width: 14),
                Expanded(child: actions),
              ],
            )
          : desktopStack([scores, const SizedBox(height: 14), actions]);
    }

    final page = Scaffold(
      appBar: AppBar(
        title: Text(
          widget.mode,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: modeHeaderGradient.colors.first,
        foregroundColor: modeHeaderForeground,
        flexibleSpace: header,
        toolbarHeight: 52,
        leading: _demo && Navigator.canPop(context)
            ? BackButton(onPressed: () => _finishDemo(leave: true))
            : null,
        actions: [
          if (_demo) ...[
            if (!isDesktopLayout(context)) ...[
              IconButton(
                tooltip: 'Настройки демо',
                onPressed: _busy ? null : _demoSettings,
                icon: const Icon(Icons.tune_rounded),
              ),
              IconButton(
                tooltip: 'Завершить демо',
                onPressed: finishDemo,
                icon: const Icon(Icons.flag_outlined),
              ),
            ],
          ] else if (!game.finished) ...[
            IconButton(
              tooltip: 'Предложить завершить',
              onPressed: _busy || offer != null ? null : () => _action('end'),
              icon: const Icon(Icons.flag_outlined),
            ),
          ],
        ],
      ),
      body: SafeArea(
        top: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (isPortraitTabletLayout(context)) {
              return DesktopBody(
                maxWidth: 820,
                child: desktopStack([
                  boardCard(
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxHeight * .55,
                        ),
                        child: board,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  matchPanels(portrait: true),
                ]),
              );
            }
            if (isDesktopLayout(context)) {
              return DesktopBody(
                scroll: constraints.maxHeight < 416,
                child: SizedBox(
                  height: max(364, constraints.maxHeight - 52),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: boardCard(Expanded(child: Center(child: board))),
                      ),
                      const SizedBox(width: 20),
                      SizedBox(
                        width: (constraints.maxWidth * .31)
                            .clamp(290, 360)
                            .toDouble(),
                        child: SingleChildScrollView(
                          child: matchPanels(portrait: false),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            final scroll =
                constraints.maxHeight < 395 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.35;
            final centeredBoard = Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(child: board),
            );
            final mobile = Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scoresPanel(false),
                  if (scroll) centeredBoard else Expanded(child: centeredBoard),
                  _demo ? demoControls() : controls(),
                ],
              ),
            );
            return scroll ? SingleChildScrollView(child: mobile) : mobile;
          },
        ),
      ),
    );
    if (!_demo) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finishDemo(leave: true);
      },
      child: page,
    );
  }
}

class GameBoard extends StatelessWidget {
  const GameBoard(
    this.game, {
    super.key,
    this.onTap,
    this.preview,
    this.highlightLastMove = false,
  });
  final List<int>? preview;
  final Game game;
  final void Function(int index)? onTap;
  final bool highlightLastMove;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final palette = Palette.of(context);
      final interactive = constraints.maxWidth >= 800;
      return AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: palette.line),
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette.dark
                    ? const [Color(0xff302a29), Color(0xff231f20)]
                    : const [Color(0xfffffbf5), Color(0xfff1e8de)],
              ),
            ),
            child: LayoutBuilder(
              builder: (ctx, inner) {
                final edge = inner.maxWidth;
                final inset = min(16.0, edge * .055);
                final step = (edge - 2 * inset) / game.size;
                Widget board = MouseRegion(
                  cursor: onTap == null
                      ? MouseCursor.defer
                      : SystemMouseCursors.precise,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: onTap == null
                        ? null
                        : (details) {
                            final x =
                                ((details.localPosition.dx - inset) / step)
                                    .round()
                                    .clamp(0, game.size);
                            final y =
                                ((details.localPosition.dy - inset) / step)
                                    .round()
                                    .clamp(0, game.size);
                            onTap!(y * game.stride + x);
                          },
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.square(edge),
                        painter: _BoardPainter(
                          game,
                          palette,
                          inset,
                          preview,
                          highlightLastMove,
                        ),
                      ),
                    ),
                  ),
                );
                if (interactive) {
                  board = InteractiveViewer(
                    minScale: 1,
                    maxScale: 3,
                    child: board,
                  );
                }
                return board;
              },
            ),
          ),
        ),
      );
    },
  );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(
    this.game,
    this.p,
    this.inset,
    this.preview,
    this.highlightLastMove,
  );
  final List<int>? preview;
  final Game game;
  final Palette p;
  final double inset;
  final bool highlightLastMove;
  @override
  void paint(Canvas canvas, Size size) {
    final step = (size.width - inset * 2) / game.size;
    final end = size.width - inset;
    Offset at(int id) =>
        Offset(inset + game.x(id) * step, inset + game.y(id) * step);
    final grid = Paint()
      ..color = p.muted.withValues(alpha: .28)
      ..strokeWidth = .8;
    final gridEdge = Paint()
      ..color = p.muted.withValues(alpha: .46)
      ..strokeWidth = 1;
    for (var i = 0; i <= game.size; i++) {
      final t = inset + i * step;
      final paint = i == 0 || i == game.size ? gridEdge : grid;
      canvas.drawLine(Offset(inset, t), Offset(end, t), paint);
      canvas.drawLine(Offset(t, inset), Offset(t, end), paint);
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
    if (game.treasures.isNotEmpty) {
      final paint = Paint()
        ..color = p.dark ? const Color(0xffffd166) : const Color(0xff9a6000);
      final radius = step * .19;
      final diamond = Path();
      for (final cell in game.treasures) {
        final x = inset + (cell % game.size + .5) * step;
        final y = inset + (cell ~/ game.size + .5) * step;
        diamond
          ..moveTo(x, y - radius)
          ..lineTo(x + radius, y)
          ..lineTo(x, y + radius)
          ..lineTo(x - radius, y)
          ..close();
      }
      canvas.drawPath(diamond, paint);
    }
    // The server tracks who controls each dot. The board shows who placed it.
    final placedColors = List<int>.of(game.colors);
    for (final move in game.moves) {
      final vertex = move['vertex'];
      final player = move['player'];
      if (vertex is int &&
          vertex >= 0 &&
          vertex < placedColors.length &&
          placedColors[vertex] != 0 &&
          player is int &&
          player >= 0 &&
          player < game.players.length) {
        placedColors[vertex] = player + 1;
      }
    }
    final lastVertex = highlightLastMove && game.moves.isNotEmpty
        ? game.moves.last['vertex']
        : null;
    for (var id = 0; id < placedColors.length; id++) {
      final color = placedColors[id];
      if (color != 0) {
        final point = at(id);
        final ink = p.player(color - 1);
        final radius = min(5.5, step * .19);
        if (id == lastVertex) {
          canvas.drawCircle(
            point,
            radius + min(4, step * .16),
            Paint()..color = ink.withValues(alpha: .25),
          );
        }
        canvas.drawCircle(point, radius, Paint()..color = ink);
      }
    }
    if (preview case final List<int> wall) {
      final color = p.player(game.active);
      final path = shape(wall)..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .12));
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: .65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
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

class ReportPage extends StatefulWidget {
  const ReportPage(this.game, {super.key});
  final Game game;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  late final _replay = GameReplay(widget.game);
  late int _turn = widget.game.moves.length;

  void _showTurn(int turn) {
    if (turn == _turn) return;
    setState(() {
      if (turn < _replay.step) _replay.reset();
      while (_replay.step < turn) {
        _replay.next();
      }
      _turn = turn;
    });
  }

  Color _qualityColor(BuildContext context, String quality) {
    if (quality == 'Хороший ход' || quality == 'Замечательный ход') {
      return Theme.of(context).brightness == Brightness.dark
          ? const Color(0xff6ad88e)
          : const Color(0xff19713c);
    }
    return Palette.of(context).red;
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final atEnd = _turn == game.moves.length;
    final position = atEnd ? game : _replay.position;
    final move = _turn == 0 ? null : game.moves[_turn - 1];
    final scores =
        (atEnd ? null : (move?['scores2'] as List?)?.cast<int>()) ??
        position.scores2;
    final evaluation =
        (atEnd ? null : move?['evaluation'] as List?)
            ?.cast<num>()
            .map((v) => v.toDouble())
            .toList() ??
        position.evaluation;
    return Scaffold(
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
                .map((p) => '${p.value} · ${formatArea(scores[p.key])} кл²')
                .join('   '),
            center: true,
          ),
          const SizedBox(height: 12),
          ActionButton(
            'Воспроизвести партию',
            () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => ReplayPage(game))),
            icon: Icons.play_arrow_rounded,
            height: 46,
          ),
          const SizedBox(height: 18),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).height * .53,
              ),
              child: GameBoard(position),
            ),
          ),
          const SizedBox(height: 12),
          EvaluationBar(evaluation),
          if (game.moves.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Ход $_turn из ${game.moves.length}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (move != null)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    '${game.players[move['player'] as int]} · ${move['action']}',
                  ),
                  Text(
                    move['quality'] as String,
                    style: TextStyle(
                      color: _qualityColor(context, move['quality'] as String),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ActionButton(
                    'Ход назад',
                    _turn == 0 ? null : () => _showTurn(_turn - 1),
                    secondary: true,
                    height: 44,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ActionButton(
                    'Ход вперёд',
                    _turn == game.moves.length
                        ? null
                        : () => _showTurn(_turn + 1),
                    height: 44,
                  ),
                ),
              ],
            ),
            if (!_replay.exact) ...[
              const SizedBox(height: 8),
              muted(
                context,
                'В старой записи часть контуров захвата может отсутствовать.',
                size: 13,
              ),
            ],
          ],
          const SizedBox(height: 20),
          if (game.moves.isEmpty)
            muted(context, 'Партия завершилась до первого хода.'),
          for (final (i, move) in game.moves.indexed) ...[
            Panel(
              onTap: () => _showTurn(i + 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${i + 1}. ${game.players[move['player'] as int]} · ${move['action']}',
                          style: TextStyle(
                            fontWeight: _turn == i + 1
                                ? FontWeight.w900
                                : FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        move['quality'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          color: _qualityColor(
                            context,
                            move['quality'] as String,
                          ),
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
}
