part of 'game.dart';

typedef _RankedMove = ({_BotMove move, double priority});
typedef _SearchBound = ({int depth, double value, int flag, _BotMove? move});

class _HybridPosition {
  _HybridPosition(this.board, this.open, this.hash, this.layout);

  final _BotPosition board;
  final List<int> open;
  final int hash;
  final int layout;
  Game get game => board.game;
  List<_RankedMove>? moves;
  double? value;
}

class _UctNode {
  _UctNode(this.position, [this.move, this.prior = 0]);

  final _HybridPosition position;
  final _BotMove? move;
  final double prior;
  final children = <_UctNode>[];
  int visits = 0;
  double total = 0;
  double get mean => total / visits;
}

class _HybridSearch {
  _HybridSearch(this.source, this.clock, this.grantBonus)
    : player = source.active,
      treasure = List.filled(source.colors.length, 0) {
    for (final cell in source.treasures) {
      if (cell < 0 || cell >= source.size * source.size) continue;
      final top = cell ~/ source.size * source.stride + cell % source.size;
      for (final p in [
        top,
        top + 1,
        top + source.stride,
        top + source.stride + 1,
      ]) {
        treasure[p]++;
      }
    }
  }

  final Game source;
  final _BotBudget clock;
  final bool grantBonus;
  final int player;
  final List<int> treasure;
  final _positions = <int, _HybridPosition>{};
  final _bounds = <int, _SearchBound>{};
  final _areas = <int, int>{};
  final _interiors = <int, Set<int>>{};
  final _validated = <(int, int), List<int>?>{};
  static const _budgetExpired = 'DotWar search budget';
  static const _endgameLimit = 'DotWar endgame enumeration budget';
  int _stopAt = 0;
  int _endgameSteps = 0;
  int _endgameUntil = 0;

  // 64-bit mixing on native Dart. The territory digest also includes its
  // owner and score; the turn and the bonus flag are independent keys.
  static int _mix(int x) {
    x = (x ^ (x >>> 30)) * 0xbf58476d1ce4e5b9;
    x = (x ^ (x >>> 27)) * 0x94d049bb133111eb;
    return x ^ (x >>> 31);
  }

  static int _stone(int point, int color) => _mix(5 * point + color + 1001);

  static int _wallKey(List<int> wall) {
    var start = 0;
    for (var i = 1; i < wall.length; i++) {
      if (wall[i] < wall[start]) start = i;
    }
    final n = wall.length;
    final step = wall[(start + 1) % n] < wall[(start + n - 1) % n] ? 1 : -1;
    var key = _mix(n);
    for (var i = 0; i < n; i++) {
      key = _mix(key ^ wall[(start + step * i) % n]);
    }
    return key;
  }

  Game _copy(Game game) =>
      Game._(
          game.size,
          game.players,
          active: game.active,
          turnSeconds: 0,
          treasures: game.treasures,
        )
        ..colors.setAll(0, game.colors)
        ..territories.addAll(game.territories)
        ..bonusTurn = game.bonusTurn;

  int _layout(Game game) {
    // Ordered so the cached validateBoundary indices match this list.
    var key = 0;
    for (final t in game.territories) {
      key = _mix(key ^ _wallKey(t.wall) ^ _mix(t.player + 4 * t.area2));
    }
    return key;
  }

  int _state(Game game, int layout) {
    var hash = layout ^ _mix(1 + 2 * game.active + (game.bonusTurn ? 1 : 0));
    for (var p = 0; p < game.colors.length; p++) {
      final color = game.colors[p];
      if (color != 0) hash ^= _stone(p, color);
    }
    return hash;
  }

  void _checkTime() {
    if (clock.elapsed >= _stopAt) throw _budgetExpired;
  }

  _HybridPosition _after(_HybridPosition position, _BotMove move) {
    final game = position.game;
    final point = move.point;
    final capture = move.capture;
    if (capture == null) {
      final active = (game.active + 1) % game.players.length;
      final hash =
          position.hash ^
          _mix(1 + 2 * game.active + (game.bonusTurn ? 1 : 0)) ^
          _mix(
            1 +
                2 *
                    (position.open.length == 1 && point != null
                        ? game.active
                        : active),
          ) ^
          (point == null ? 0 : _stone(point, game.turnColor));
      final known = _positions[hash];
      if (known != null) return known;
      final next = _copy(game);
      if (point != null) next.colors[point] = next.turnColor;
      final open = [
        for (final p in position.open)
          if (p != point) p,
      ];
      next._completeTurn(extra: false, hasAvailable: open.isNotEmpty);
      return _remember(
        next,
        open,
        hash,
        position.layout,
        position,
        quiet: true,
      );
    }
    final next = _copy(game);
    if (point != null) next.colors[point] = next.turnColor;
    final wall = capture.capture.wall;
    next._applyCapture(
      Territory(next.active, wall, capture.area2),
      capture.capture.captured,
    );
    final inside = _inside(game, wall);
    final open = [
      for (final p in position.open)
        if (p != point && !inside.contains(p)) p,
    ];
    next._completeTurn(
      extra: grantBonus && !game.bonusTurn,
      hasAvailable: open.isNotEmpty,
    );
    final layout = _layout(next);
    final hash = _state(next, layout);
    return _positions[hash] ??
        _remember(next, open, hash, layout, position, quiet: false);
  }

  _HybridPosition _remember(
    Game game,
    List<int> open,
    int hash,
    int layout,
    _HybridPosition parent, {
    required bool quiet,
  }) {
    final result = _HybridPosition(
      _BotPosition(game, clock, parent: parent.board, quiet: quiet),
      open,
      hash,
      layout,
    );
    if (_positions.length < 5000) _positions[hash] = result;
    return result;
  }

  Set<int> _inside(Game game, List<int> wall) =>
      _interiors.putIfAbsent(_wallKey(wall), () {
        var left = game.size, right = 0, top = game.size, bottom = 0;
        for (final p in wall) {
          left = min(left, game.x(p));
          right = max(right, game.x(p));
          top = min(top, game.y(p));
          bottom = max(bottom, game.y(p));
        }
        return {
          for (var y = top + 1; y < bottom; y++)
            for (var x = left + 1; x < right; x++)
              if (game.strictlyInside(x * 4, y * 4, wall)) y * game.stride + x,
        };
      });

  _BotCapture? _capture(_HybridPosition position, List<int> wall, int color) {
    final game = position.game;
    final key = _wallKey(wall);
    final removed = _validated.putIfAbsent((position.layout, key), () {
      final result = validateBoundary(
        game.size,
        game.colors,
        position.board.walls,
        wall,
      );
      return result.error == null ? result.captured : null;
    });
    if (removed == null) return null;
    final area = _areas.putIfAbsent(key, () => game._area2(wall));
    var swing = area;
    for (final i in removed) {
      final old = game.territories[i];
      swing += old.player == color - 1 ? -old.area2 : old.area2;
    }
    var taken = 0;
    for (final p in _inside(game, wall)) {
      if (game.colors[p] != 0 && game.colors[p] != color) taken++;
    }
    return (
      capture: (wall: wall, captured: removed),
      area2: area,
      swing: swing,
      taken: taken,
    );
  }

  static double _gain(_BotCapture? capture) =>
      capture == null ? 0 : capture.swing + .8 * capture.taken;

  double _placement(_HybridPosition position, int point, int color) {
    final game = position.game;
    final links = position.board.links(point, color);
    var free = 0, enemy = 0, extension = 0;
    for (final p in position.board.neighbors[point]) {
      final owner = game.colors[p];
      if (owner == 0 && position.board.edge(point, p)) {
        free++;
        if (position.board.links(p, color).isNotEmpty) extension++;
      } else if (owner != 0 && owner != color) {
        enemy++;
      }
    }
    final distance =
        (game.x(point) - game.size * .5).abs() +
        (game.y(point) - game.size * .5).abs();
    return min(links.length, 3) * .52 +
        extension * .21 +
        free * .12 -
        enemy * .16 +
        treasure[point] * .7 -
        distance * .055;
  }

  void _scan(
    _HybridPosition position,
    int color,
    Iterable<int> starts,
    Map<int?, List<_BotCapture>> captures, {
    required bool thorough,
    required int until,
  }) {
    final game = position.game;
    final seen = <int>{};
    final board = position.board;
    for (final start in starts) {
      if (clock.elapsed >= until) return;
      if (board.links(start, color).length < 2) continue;
      final point = game.colors[start] == 0 ? start : null;
      void visit(List<int> wall) {
        final key = _wallKey(wall);
        // A placement and an existing wall are different actions. All walls
        // from this start contain it; only the existing walls need global dedup.
        if (point == null && !seen.add(key)) return;
        final capture = _capture(position, wall, color);
        if (capture == null || capture.swing <= 0) return;
        final list = captures.putIfAbsent(point, () => []);
        if (list.any((previous) => _wallKey(previous.capture.wall) == key))
          return;
        list.add(capture);
        list.sort((a, b) => _gain(b).compareTo(_gain(a)));
        if (list.length > (point == null ? 8 : 3)) list.removeLast();
      }

      if (point != null) game.colors[point] = color;
      try {
        if (thorough) {
          for (final wall in board.perimeterWalls(start, color)) {
            visit(wall);
          }
          if (clock.elapsed < until && point != null) {
            game._findNewCycle(
              start,
              position: board,
              player: color - 1,
              visitWall: visit,
            );
          }
        } else {
          for (final wall in board.localWalls(start, color)) {
            visit(wall);
          }
        }
      } finally {
        if (point != null) game.colors[point] = 0;
      }
    }
  }

  List<_RankedMove> _generate(_HybridPosition position, {bool root = false}) {
    final saved = position.moves;
    if (saved != null) return saved;
    final game = position.game;
    if (game.finished) return const [];
    final ours = <int?, List<_BotCapture>>{};
    final theirs = <int?, List<_BotCapture>>{};
    final color = game.turnColor;
    final opponent = (game.active + 1) % game.players.length + 1;
    final until = _stopAt;

    Iterable<int> starts(int side) sync* {
      yield* position.open;
      for (var p = 0; p < game.colors.length; p++) {
        if (game.colors[p] == side) yield p;
      }
    }

    _scan(position, color, starts(color), ours, thorough: false, until: until);
    _scan(
      position,
      opponent,
      starts(opponent),
      theirs,
      thorough: false,
      until: until,
    );
    if (root) {
      final end = min(until, max(1000, clock.limit ~/ 6));
      _scan(position, color, starts(color), ours, thorough: true, until: end);
      _scan(
        position,
        opponent,
        starts(opponent),
        theirs,
        thorough: true,
        until: end,
      );
    } else {
      _checkTime();
    }

    final threats = theirs.entries.toList()
      ..sort((a, b) => _gain(b.value.first).compareTo(_gain(a.value.first)));
    final firstThreat = _gain(threats.firstOrNull?.value.first);
    final secondThreat = _gain(threats.skip(1).firstOrNull?.value.first);
    final moves = <_RankedMove>[];
    void add(int? point, _BotCapture? capture, double build) {
      var danger = firstThreat;
      if (point != null && threats.firstOrNull?.key == point)
        danger = secondThreat;
      if (capture != null && danger > 0) {
        final wall = capture.capture.wall;
        final inside = _inside(game, wall);
        danger = 0;
        for (final threat in threats.take(8)) {
          if (point != null && threat.key == point ||
              inside.contains(threat.key))
            continue;
          for (final reply in threat.value) {
            if (reply.capture.wall.any(inside.contains)) continue;
            danger = max(danger, _gain(reply));
          }
        }
      }
      final extra = capture != null && grantBonus && !game.bonusTurn;
      moves.add((
        move: (point: point, capture: capture),
        priority:
            build +
            _gain(capture) * 2.4 +
            (firstThreat - danger * (extra ? .55 : 1)) * 2,
      ));
    }

    for (final point in position.open) {
      final build = _placement(position, point, color);
      add(point, null, build);
      for (final capture in ours[point] ?? const <_BotCapture>[]) {
        add(point, capture, build);
      }
    }
    for (final capture in ours[null] ?? const <_BotCapture>[]) {
      add(null, capture, -.9);
    }
    if (game.bonusTurn) add(null, null, -4);
    moves.sort((a, b) {
      final rank = b.priority.compareTo(a.priority);
      return rank != 0
          ? rank
          : (a.move.point ?? -1).compareTo(b.move.point ?? -1);
    });

    final scores = game.scores2;
    final rival = [
      for (var p = 0; p < scores.length; p++)
        if (p != player) scores[p],
    ].reduce(max);
    final area = (scores[player] - rival).toDouble();
    final ownAttacks = ours.values.map((list) => _gain(list.first)).toList()
      ..sort((a, b) => b.compareTo(a));
    final best = ownAttacks.firstOrNull ?? 0;
    final fork = ownAttacks.skip(1).firstOrNull ?? 0;
    final pressure =
        .31 * best + .13 * fork - .22 * firstThreat - .19 * secondThreat;
    position.value =
        area +
        (game.active == player ? pressure : -pressure) +
        _structure(position);
    if (!root) _checkTime();
    return position.moves = root || moves.length <= 28
        ? moves
        : moves.sublist(0, 28);
  }

  double _structure(_HybridPosition position) {
    final game = position.game;
    final builds = List<double>.filled(game.players.length, 0);
    final open = position.open.toSet();
    for (var p = 0; p < game.colors.length; p++) {
      final color = game.colors[p];
      if (color == 0) continue;
      var free = 0, hostile = 0;
      for (final n in position.board.neighbors[p]) {
        if (open.contains(n) && position.board.edge(p, n)) free++;
        if (game.colors[n] != 0 && game.colors[n] != color) hostile++;
      }
      if (free == 0) continue;
      final adjacent = position.board.links(p, color).length;
      builds[color - 1] +=
          .08 * min(adjacent, 4) +
          .12 * min(free, 5) -
          .12 * max(0, hostile - adjacent) +
          .12 * treasure[p];
    }
    final other = [
      for (var p = 0; p < builds.length; p++)
        if (p != player) builds[p],
    ].reduce(max);
    return (builds[player] - other) * min(1, position.open.length / 7);
  }

  double _terminal(_HybridPosition position) {
    final scores = position.game.scores2;
    final enemy = [
      for (var p = 0; p < scores.length; p++)
        if (p != player) scores[p],
    ].reduce(max);
    final difference = scores[player] - enemy;
    return difference * 1.0 + difference.sign * .5;
  }

  double _evaluate(_HybridPosition position) {
    if (position.game.finished) return _terminal(position);
    if (position.value == null) _generate(position);
    return position.value!;
  }

  double _minimax(
    _HybridPosition position,
    int depth,
    double alpha,
    double beta,
  ) {
    _checkTime();
    if (position.game.finished) return _terminal(position);
    if (depth == 0) return _evaluate(position);
    final cached = _bounds[position.hash];
    final lower = alpha, upper = beta;
    if (cached != null && cached.depth >= depth) {
      if (cached.flag == 0) return cached.value;
      if (cached.flag > 0) alpha = max(alpha, cached.value);
      if (cached.flag < 0) beta = min(beta, cached.value);
      if (alpha >= beta) return cached.value;
    }
    final moves = _generate(position);
    final limit = depth == 1
        ? 7
        : depth == 2
        ? 9
        : 12;
    final preferred = cached?.move;
    final ordered = [
      if (preferred != null) preferred,
      for (final entry in moves.take(limit))
        if (entry.move != preferred) entry.move,
    ];
    final maximize = position.game.active == player;
    var best = maximize ? -double.infinity : double.infinity;
    _BotMove? bestMove;
    for (final move in ordered) {
      final value = _minimax(_after(position, move), depth - 1, alpha, beta);
      if (maximize ? value > best : value < best) {
        best = value;
        bestMove = move;
      }
      if (maximize) {
        alpha = max(alpha, best);
      } else {
        beta = min(beta, best);
      }
      if (alpha >= beta) break;
    }
    if ((cached?.depth ?? 0) <= depth && _bounds.length < 15000) {
      _bounds[position.hash] = (
        depth: depth,
        value: best,
        flag: best <= lower
            ? -1
            : best >= upper
            ? 1
            : 0,
        move: bestMove,
      );
    }
    return best;
  }

  _BotMove? choose() {
    final open = <int>[];
    for (var p = 0; p < source.colors.length; p++) {
      if (source.available(p)) open.add(p);
    }
    if (open.isEmpty) return null;
    var best = (
      point: open[open.length ~/ 2] as int?,
      capture: null as _BotCapture?,
    );
    if (clock.exhausted) return best;

    final game = _copy(source);
    final layout = _layout(game);
    final root = _HybridPosition(
      _BotPosition(game, clock),
      open,
      _state(game, layout),
      layout,
    );
    _stopAt = min(clock.limit, max(1500, clock.limit ~/ 4));
    final ranked = _generate(root, root: true);
    best = ranked.first.move;
    if (clock.exhausted) return best;

    if (open.length <= 4 && clock.limit >= 40000) {
      _endgameUntil = min(clock.limit ~/ 4, clock.elapsed + clock.limit ~/ 8);
      _endgameSteps = 0;
      try {
        final result = _solve(root, -double.infinity, double.infinity, {});
        return result.move ?? best;
      } on String catch (error) {
        if (error != _endgameLimit) rethrow;
      }
    }

    _stopAt = clock.limit * 5 ~/ 9;
    final breadth = min(ranked.length, open.length > 100 ? 14 : 22);
    var tactical = <_BotMove, double>{};
    var candidates = [for (final rank in ranked.take(breadth)) rank.move];
    for (var depth = 1; depth <= 9; depth++) {
      final values = <_BotMove, double>{};
      try {
        for (final move in candidates) {
          final value = _minimax(
            _after(root, move),
            depth - 1,
            -double.infinity,
            double.infinity,
          );
          values[move] = value;
        }
      } on String catch (error) {
        if (error != _budgetExpired) rethrow;
        if (tactical.isEmpty && values.isNotEmpty) {
          tactical = values;
          best = values.keys.reduce((a, b) => values[a]! >= values[b]! ? a : b);
        }
        break;
      }
      // Keep ordering stable on evaluation ties.
      final order = {
        for (var i = 0; i < candidates.length; i++) candidates[i]: i,
      };
      candidates.sort((a, b) {
        final cmp = values[b]!.compareTo(values[a]!);
        return cmp != 0 ? cmp : order[a]!.compareTo(order[b]!);
      });
      tactical = values;
      best = candidates.first;
      if (depth >= 2 && candidates.length > 12)
        candidates = candidates.sublist(0, 12);
      if (depth >= 4 && candidates.length > 8)
        candidates = candidates.sublist(0, 8);
      if (candidates.every((move) => _after(root, move).game.finished))
        return best;
    }
    if (tactical.isEmpty || clock.exhausted) return best;
    _stopAt = clock.limit;
    return _mcts(root, ranked, tactical, best);
  }

  _BotMove _mcts(
    _HybridPosition root,
    List<_RankedMove> ranked,
    Map<_BotMove, double> tactical,
    _BotMove fallback,
  ) {
    final tree = _UctNode(root);
    final top = tactical[fallback]!;
    final scale = max(3.0, root.game.size * .65);
    double reward(double value) {
      final x = (value - top) / scale;
      return x / (1 + x.abs());
    }

    final rootMoves = [
      for (final entry in ranked)
        if (tactical.containsKey(entry.move)) entry.move,
    ]..sort((a, b) => tactical[b]!.compareTo(tactical[a]!));
    for (var iteration = 0; iteration < 10000; iteration++) {
      if (clock.exhausted) break;
      final path = [tree];
      var node = tree;
      try {
        for (
          var depth = 0;
          depth < 12 && !node.position.game.finished;
          depth++
        ) {
          _checkTime();
          final atRoot = identical(node, tree);
          final moves = atRoot ? null : _generate(node.position);
          final count = atRoot ? rootMoves.length : moves!.length;
          final limit = min(count, 2 + (sqrt(node.visits) * 1.45).floor());
          if (node.children.length < limit) {
            final index = node.children.length;
            final move = atRoot ? rootMoves[index] : moves![index].move;
            final prior = atRoot
                ? .45 * reward(tactical[move]!)
                : .2 / (1 + index);
            final child = _UctNode(_after(node.position, move), move, prior);
            node.children.add(child);
            path.add(child);
            node = child;
            break;
          }
          final sign = node.position.game.active == player ? 1 : -1;
          final explore = .52 * sqrt(log(node.visits + 1));
          double uct(_UctNode child) =>
              sign * child.mean +
              explore / sqrt(child.visits) +
              child.prior / sqrt(child.visits);
          node = node.children.reduce((a, b) => uct(a) >= uct(b) ? a : b);
          path.add(node);
        }
        var rollout = node.position;
        for (var ply = 0; ply < 2 && !rollout.game.finished; ply++) {
          final moves = _generate(rollout);
          rollout = _after(rollout, moves.first.move);
        }
        final value = reward(_evaluate(rollout));
        for (final step in path) {
          step.visits++;
          step.total += value;
        }
      } on String catch (error) {
        if (error != _budgetExpired) rethrow;
        break;
      }
    }
    _UctNode? chosen;
    double score(_UctNode child) =>
        .55 * reward(tactical[child.move]!) +
        .45 * child.mean -
        .22 / sqrt(child.visits);
    for (final child in tree.children) {
      if (child.visits >= 3 && (chosen == null || score(child) > score(chosen)))
        chosen = child;
    }
    return chosen?.move ?? fallback;
  }

  void _checkEndgame() {
    if (++_endgameSteps >= 120000 || clock.elapsed >= _endgameUntil) {
      throw _endgameLimit;
    }
  }

  // Enumerate every simple wall (including walls made entirely of existing
  // stones). A result is exact only if all necessary branches reach Game's
  // terminal condition within the reserved time.
  Iterable<_BotMove> _allMoves(_HybridPosition position) sync* {
    final game = position.game;
    final color = game.turnColor;
    final board = position.board;
    final seen = <(int?, int)>{};
    for (final point in <int?>[...position.open, null]) {
      if (point != null) yield (point: point, capture: null);
      Iterable<List<int>> walls(int start) sync* {
        final wall = [start];
        final used = {start};
        bool crossesWall(int a, int b) {
          for (var i = 1; i < wall.length; i++) {
            if (game.crosses(a, b, wall[i - 1], wall[i])) return true;
          }
          return false;
        }

        Iterable<List<int>> visit(int at) sync* {
          _checkEndgame();
          if (wall.length >= 3 &&
              game.adjacent(at, start) &&
              board.edge(at, start) &&
              wall[1] < at &&
              !crossesWall(at, start)) {
            yield List.of(wall);
          }
          for (final p in board.links(at, color)) {
            if (point == null && p < start ||
                used.contains(p) ||
                crossesWall(at, p))
              continue;
            wall.add(p);
            used.add(p);
            yield* visit(p);
            wall.removeLast();
            used.remove(p);
          }
        }

        yield* visit(start);
      }

      final starts = point == null
          ? [
              for (var p = 0; p < game.colors.length; p++)
                if (game.colors[p] == color) p,
            ]
          : [point];
      final captures = <_BotMove>[];
      if (point != null) game.colors[point] = color;
      try {
        for (final start in starts) {
          for (final wall in walls(start)) {
            if (!seen.add((point, _wallKey(wall)))) continue;
            final capture = _capture(position, wall, color);
            if (capture != null) captures.add((point: point, capture: capture));
          }
        }
      } finally {
        if (point != null) game.colors[point] = 0;
      }
      yield* captures;
    }
    if (game.bonusTurn) yield (point: null, capture: null);
  }

  ({double value, _BotMove? move}) _solve(
    _HybridPosition position,
    double alpha,
    double beta,
    Map<int, _SearchBound> table,
  ) {
    _checkEndgame();
    if (position.game.finished) return (value: _terminal(position), move: null);
    final cached = table[position.hash];
    if (cached != null &&
        (cached.flag == 0 ||
            cached.flag < 0 && cached.value <= alpha ||
            cached.flag > 0 && cached.value >= beta)) {
      return (value: cached.value, move: cached.move);
    }
    final lower = alpha, upper = beta;
    final maximize = position.game.active == player;
    var best = maximize ? -double.infinity : double.infinity;
    _BotMove? bestMove;
    final moves = _allMoves(position).toList()
      ..sort((a, b) => _gain(b.capture).compareTo(_gain(a.capture)));
    for (final move in moves) {
      final value = _solve(_after(position, move), alpha, beta, table).value;
      if (maximize ? value > best : value < best) {
        best = value;
        bestMove = move;
      }
      if (maximize) {
        alpha = max(alpha, best);
      } else {
        beta = min(beta, best);
      }
      if (alpha >= beta) break;
    }
    table[position.hash] = (
      depth: 0,
      value: best,
      flag: best <= lower
          ? -1
          : best >= upper
          ? 1
          : 0,
      move: bestMove,
    );
    return (value: best, move: bestMove);
  }
}
