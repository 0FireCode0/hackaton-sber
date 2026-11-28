part of 'game.dart';

const _dx = [1, 1, 0, -1, -1, -1, 0, 1];
const _dy = [0, 1, 1, 1, 0, -1, -1, -1];
const _timeout = _SearchTimeout();
const _win = 10000.0;

class _SearchTimeout implements Exception {
  const _SearchTimeout();
}

class _Shape {
  _Shape(this.wall, this.area2, this.removed, this.key);
  final List<int> wall;
  final int area2, key;
  final List<int> removed;
}

class _Action {
  const _Action(this.vertex, this.shape, this.rank);
  final int? vertex;
  final _Shape? shape;
  final double rank;
  int get key => (shape?.key ?? 0) * 443 + (vertex ?? -1);
  BotMove get move => (vertex: vertex, wall: shape?.wall);
}

// Only wall geometry (not colors or turn) is shared across placements.
class _Geometry {
  _Geometry(Game game, this.edges)
    : walls = [for (final t in game.territories) t.wall],
      inside = List.filled(game.colors.length, false),
      _links = List.filled(game.colors.length * 8, 0) {
    for (final wall in walls) {
      var left = game.size, right = 0, top = game.size, bottom = 0;
      for (final v in wall) {
        final x = game.x(v), y = game.y(v);
        left = min(left, x);
        right = max(right, x);
        top = min(top, y);
        bottom = max(bottom, y);
      }
      for (var y = top + 1; y < bottom; y++) {
        for (var x = left + 1; x < right; x++) {
          final v = y * game.stride + x;
          inside[v] = inside[v] || game.strictlyInside(4 * x, 4 * y, wall);
        }
      }
    }
  }

  final List<int> edges;
  final List<List<int>> walls;
  final List<bool> inside;
  final List<int> _links;
  final _shapes = <int, _Shape?>{};

  int neighbor(Game game, int vertex, int direction) {
    final slot = vertex * 8 + direction;
    final next = edges[slot];
    if (next < 0 || inside[next]) return -1;
    if (walls.isEmpty) return next;
    var state = _links[slot];
    if (state == 0) {
      state = game.edgeFree(vertex, next) ? 1 : -1;
      _links[slot] = state;
      _links[next * 8 + ((direction + 4) & 7)] = state;
    }
    return state == 1 ? next : -1;
  }

  _Shape? validate(Game game, List<int> wall) {
    final key = _wallKey(wall);
    return _shapes.putIfAbsent(key, () {
      final result = validateBoundary(game.size, game.colors, walls, wall);
      if (result.error != null) return null;
      return _Shape(List.of(wall), game._area2(wall), result.captured, key);
    });
  }
}

int _mix(int a, int b) => (a ^ b) * 0x100000001b3;

int _wallKey(List<int> wall) {
  var start = 0;
  for (var i = 1; i < wall.length; i++) {
    if (wall[i] < wall[start]) start = i;
  }
  final forward = wall[(start + 1) % wall.length];
  final backward = wall[(start + wall.length - 1) % wall.length];
  final step = forward < backward ? 1 : wall.length - 1;
  var pos = start, hash = wall.length;
  for (var i = 0; i < wall.length; i++) {
    hash = _mix(hash, wall[pos] + 1);
    pos = (pos + step) % wall.length;
  }
  return hash;
}

class _Position {
  _Position(this.game, this.geometry, this.hash, this.free);
  final Game game;
  final _Geometry geometry;
  final int hash, free;
  List<_Action>? actions, exactActions;
  double? value;
}

class _Entry {
  const _Entry(this.depth, this.value, this.bound, this.best, [this.horizon = false]);
  final int depth, bound, best;
  final double value;
  final bool horizon;
}

class _Node {
  _Node(this.position, [this.action]);
  final _Position position;
  final _Action? action;
  final children = <_Node>[];
  int visits = 0;
  double value = 0;
}

class _HardBot {
  _HardBot(this.game, Duration budget)
    : _budget = budget.inMicroseconds.clamp(0, 5000000),
      _player = game.active,
      _edges = List.filled(game.colors.length * 8, -1),
      _cellWeights = List.filled(game.size * game.size, 1) {
    for (final cell in game.treasures) {
      _cellWeights[cell] = 6;
    }
    for (var v = 0; v < game.colors.length; v++) {
      for (var d = 0; d < 8; d++) {
        final x = game.x(v) + _dx[d], y = game.y(v) + _dy[d];
        if (x >= 0 && x <= game.size && y >= 0 && y <= game.size) {
          _edges[v * 8 + d] = y * game.stride + x;
        }
      }
    }
  }

  final Game game;
  final int _budget, _player;
  final List<int> _edges;
  final List<int> _cellWeights;
  final _clock = Stopwatch()..start();
  final _positions = <int, _Position>{};
  final _geometry = <int, _Geometry>{};
  final _table = <int, _Entry>{};
  final _exactTable = <int, _Entry>{};
  late int _limit = _budget;
  var _iterations = 0;
  var _horizons = 0;
  _Action? _rootImprovement;
  var _fallback = const _Action(null, null, double.negativeInfinity);

  void _checkTime() {
    if (_clock.elapsedMicroseconds >= _limit) throw _timeout;
  }

  BotMove choose() {
    final position = _position(game);
    if (position.free == 0) return _fallback.move;
    // A timeout even during root generation must still return a legal move.
    for (var v = 0; v < game.colors.length; v++) {
      if (game.colors[v] != 0 || position.geometry.inside[v]) continue;
      final rank = _placement(position, v, game.turnColor);
      if (rank > _fallback.rank) _fallback = _Action(v, null, rank);
    }
    List<_Action> actions;
    try {
      actions = _actions(position, wide: true);
      if (actions.length == 1) {
        // The last free point might complete a contour missed by the bounded
        // scan. Try exhaustive geometry before committing to a quiet finish.
        actions = position.actions = _actions(position, exact: true);
      }
    } on _SearchTimeout {
      return _fallback.move;
    }
    var best = actions.first;
    if (actions.length == 1) return best.move;
    final root = _Node(position);
    final remaining = max(0, _budget - _clock.elapsedMicroseconds);
    final start = _clock.elapsedMicroseconds;
    var depth = 2;
    _limit = start + remaining * 35 ~/ 100;
    try {
      best = _rootSearch(position, actions, best, depth++);
    } on _SearchTimeout {
      depth = 2;
      best = _rootImprovement ?? best;
    }

    _limit = start + remaining * 59 ~/ 100;
    _grow(root, 10000);
    // UCT orders the next alpha-beta pass and supplies a provisional result
    // when there was no tactical comparison yet.
    final explored = {
      for (final child in root.children) child.action!.key: child,
    };
    double priority(_Action action) {
      final child = explored[action.key];
      final prior = action.rank / (8 + action.rank.abs());
      if (child == null) return prior;
      return prior + child.value / (child.visits + 4) + .05 * log(child.visits + 1);
    }
    final ordered = List<_Action>.of(actions)
      ..sort((a, b) => priority(b).compareTo(priority(a)));
    if (depth == 2 && _rootImprovement == null && root.children.isNotEmpty) {
      best = ordered.first;
    }

    // In a small endgame include every contour and every placement. If the
    // enumeration or the proof times out, keep the last completed result.
    final exact = position.free <= 6;
    _limit = exact ? start + remaining * 78 ~/ 100 : _budget;
    try {
      for (; depth <= min(12, max(5, position.free + 3)); depth++) {
        best = _rootSearch(position, ordered, best, depth);
        final entry = _table[position.hash]!;
        if (entry.value >= _win) break;
      }
    } on _SearchTimeout {
      best = _rootImprovement ?? best;
    }
    if (exact) {
      _limit = _budget;
      try {
        final exhaustive = _actions(position, exact: true);
        for (var d = 2; d <= 16; d++) {
          _horizons = 0;
          final proved = _rootSearch(position, exhaustive, best, d, exact: true);
          if (_horizons == 0) return proved.move;
        }
      } on _SearchTimeout {
        // Unproved endgame: fall back to the bounded search.
      }
    }
    return best.move;
  }

  _Position _position(Game state) {
    var hash = _mix(state.active + 1, state.bonusTurn ? 2 : 1);
    var geometryKey = 0;
    var ownedWalls = 0;
    for (final t in state.territories) {
      final wallKey = _wallKey(t.wall);
      geometryKey = _mix(geometryKey, wallKey);
      final owned = _mix(wallKey ^ (wallKey >>> 31), t.player + 1);
      ownedWalls += owned ^ (owned >>> 23);
    }
    hash = _mix(hash, ownedWalls);
    for (var v = 0; v < state.colors.length; v++) {
      hash = _mix(hash, state.colors[v]);
    }
    final known = _positions[hash];
    if (known != null) return known;
    if (_geometry.length >= 1024) _geometry.clear();
    final geometry = _geometry.putIfAbsent(
      geometryKey,
      () => _Geometry(state, _edges),
    );
    var free = 0;
    for (var v = 0; v < state.colors.length; v++) {
      if (!geometry.inside[v] && state.colors[v] == 0) free++;
    }
    final position = _Position(state, geometry, hash, free);
    if (_positions.length < 12000) _positions[hash] = position;
    return position;
  }

  _Position _play(_Position parent, _Action action) {
    final state = Game._searchCopy(parent.game);
    if (action.vertex case final int v) state.colors[v] = state.turnColor;
    final shape = action.shape;
    if (shape != null) {
      state._applyCapture(
        Territory(state.active, shape.wall, shape.area2),
        shape.removed,
      );
    }
    final extras = shape != null && !state.bonusTurn;
    // The transposition key describes the resulting active seat, which
    // need not change after applying a capture.
    final hasAvailable = shape == null
        ? parent.free > (action.vertex == null ? 0 : 1)
        : Iterable<int>.generate(state.colors.length).any(state.available);
    state._advanceTurn(extra: extras, hasAvailable: hasAvailable);
    return _position(state);
  }

  List<_Action> _actions(
    _Position position, {
    bool wide = false,
    bool exact = false,
  }) {
    final cached = exact ? position.exactActions : position.actions;
    if (cached != null) return cached;
    _checkTime();
    final state = position.game;
    final color = state.turnColor;
    final captures = <_Action>[];
    final blocked = wide ? List<double>.filled(state.colors.length, 0) : null;
    final captureAt = List<bool>.filled(state.colors.length, false);
    final contours = _Contours(this, position);
    contours.scan(color, wide: wide, exact: exact, (vertex, shape) {
      final value = _captureRank(position, shape, state.active);
      final rank = value + (vertex == null ? 0 : .3 * _placement(position, vertex, color));
      final action = _Action(vertex, shape, rank);
      captures.add(action);
      if (vertex != null) captureAt[vertex] = true;
      if (wide && rank > _fallback.rank) _fallback = action;
    });
    if (blocked != null) {
      for (var p = 0; p < state.players.length; p++) {
        if (p == state.active) continue;
        contours.scan(p + 1, wide: wide, (vertex, shape) {
          if (vertex == null) return;
          final value = _captureRank(position, shape, p);
          blocked[vertex] = max(blocked[vertex], value);
        });
      }
    }
    if (!exact) {
      captures.sort(_compare);
      final counts = List<int>.filled(state.colors.length + 1, 0);
      captures.removeWhere((a) {
        final key = a.vertex ?? state.colors.length;
        return ++counts[key] > (a.vertex == null ? 8 : 2);
      });
    }
    final actions = <_Action>[...captures];
    for (var v = 0; v < state.colors.length; v++) {
      if (state.colors[v] != 0 || position.geometry.inside[v]) continue;
      // A capture at this point can still be declined. Keep both choices,
      // but prefer the wall unless it forfeits a stronger continuation.
      final value = _placement(position, v, color);
      final denial = blocked == null ? 0 : .50 * blocked[v];
      actions.add(_Action(v, null, value + denial - (captureAt[v] ? .8 : 0)));
    }
    if (state.bonusTurn) actions.add(const _Action(null, null, -10));
    actions.sort(_compare);
    if (exact) {
      position.exactActions = actions;
    } else {
      position.actions = actions;
    }
    return actions;
  }

  static int _compare(_Action a, _Action b) {
    final rank = b.rank.compareTo(a.rank);
    if (rank != 0) return rank;
    final vertex = (a.vertex ?? -1).compareTo(b.vertex ?? -1);
    return vertex != 0 ? vertex : a.key.compareTo(b.key);
  }

  double _captureRank(_Position position, _Shape shape, int player) {
    final state = position.game;
    var swing = shape.area2;
    for (final index in shape.removed) {
      final t = state.territories[index];
      swing += t.player == player ? -t.area2 : t.area2;
    }
    final taken = state._enclosedPoints(shape.wall, player + 1);
    return 2.8 + 3.6 * swing + 3.0 * taken;
  }

  double _placement(_Position position, int v, int color) {
    final state = position.game;
    var own = 0, enemy = 0, open = 0, links = 0, enemyMask = 0;
    for (var d = 0; d < 8; d++) {
      final q = position.geometry.neighbor(state, v, d);
      if (q < 0) continue;
      final c = state.colors[q];
      if (c == 0) {
        open++;
        // Favor creating several distinct ways to close a wall next turn.
        for (var step = -1; step <= 1; step += 2) {
          final s = position.geometry.neighbor(state, v, (d + step) & 7);
          if (s >= 0 && state.colors[s] == color) links++;
        }
      } else if (c == color) {
        own++;
      } else {
        enemy++;
        enemyMask |= 1 << d;
      }
    }
    final px = state.x(v), py = state.y(v);
    final center = (px * 2 - state.size).abs() + (py * 2 - state.size).abs();
    var treasure = 0.0;
    if (state.treasures.isNotEmpty) {
      for (var y = max(0, py - 1); y <= min(state.size - 1, py); y++) {
        for (var x = max(0, px - 1); x <= min(state.size - 1, px); x++) {
          if (_cellWeights[y * state.size + x] == 1) continue;
          final a = y * state.stride + x;
          final control = _cellControl(position, a, color, placed: v);
          treasure += .85 * max(0, control);
        }
      }
    }
    return .9 * min(own, 3) + .25 * open + .42 * links +
        .32 * min(enemy, 3) + (_triangle(enemyMask) ? .95 : 0) +
        treasure - .09 * center - (open <= 1 ? 1.2 : 0);
  }

  double _evaluate(_Position position) => position.value ??= _score(position);

  double _score(_Position position) {
    final state = position.game;
    final area = state.scores2;
    var other = 0;
    for (var p = 0; p < area.length; p++) {
      if (p != _player) other = max(other, area[p]);
    }
    final swing = area[_player] - other;
    if (state.finished) {
      return swing == 0 ? 0 : swing.sign * (_win + swing.abs() * 3.5);
    }
    final color = _player + 1;
    var value = 3.5 * swing.toDouble();
    var ownThreats = 0, opponentThreats = 0;
    for (var v = 0; v < state.colors.length; v++) {
      if (position.geometry.inside[v]) continue;
      final current = state.colors[v];
      var own = 0, enemy = 0, open = 0, ownMask = 0, enemyMask = 0;
      for (var d = 0; d < 8; d++) {
        final q = position.geometry.neighbor(state, v, d);
        if (q < 0) continue;
        final c = state.colors[q];
        if (c == color) {
          own++;
          ownMask |= 1 << d;
        } else if (c != 0) {
          enemy++;
          enemyMask |= 1 << d;
        } else {
          open++;
        }
      }
      if (current == 0) {
        if (own > 1 && _triangle(ownMask)) ownThreats++;
        if (enemy > 1 && _triangle(enemyMask)) opponentThreats++;
        // A surplus of independent fronts is harder to shut down in one move.
        value += .11 * (min(own, 3) - min(enemy, 3));
      } else if (current == color) {
        value += .18 * min(own, 3) + .12 * open - .16 * max(0, enemy - own);
      } else {
        value -= .18 * min(enemy, 3) + .12 * open - .16 * max(0, own - enemy);
      }
    }
    for (var y = 0; y < state.size; y++) {
      for (var x = 0; x < state.size; x++) {
        final control = _cellControl(position, y * state.stride + x, color);
        value += .30 * _cellWeights[y * state.size + x] * control;
      }
    }
    return value + 1.6 * (min(ownThreats, 3) - min(opponentThreats, 3)) +
        .48 * (sqrt(ownThreats) - sqrt(opponentThreats)) +
        (state.active == _player ? .3 : -.3);
  }

  // Unclaimed cells with one side established offer room to expand. Each
  // vacant corner of a treasure is also a possible entry point to its area.
  double _cellControl(_Position position, int corner, int color, {int? placed}) {
    final state = position.game;
    var own = 0, enemy = 0, open = 0;
    for (var i = 0; i < 4; i++) {
      final v = corner + (i & 1) + (i >> 1) * state.stride;
      if (position.geometry.inside[v]) continue;
      final c = v == placed ? color : state.colors[v];
      if (c == color) {
        own++;
      } else if (c == 0) {
        open++;
      } else {
        enemy++;
      }
    }
    if (open == 0 || own == enemy) return 0;
    final lead = own - enemy;
    return (lead > 0 ? 1 : -1) * (enemy == 0 || own == 0 ? 1.0 : .20) *
        (lead.abs() == 1 ? .34 : lead.abs() == 2 ? 1.20 : 1.48);
  }

  static bool _triangle(int mask) {
    final ring = mask | (mask << 8);
    return (ring & (ring >> 1) & 255) != 0 || (ring & (ring >> 2) & 0x55) != 0;
  }

  _Action _rootSearch(
    _Position position,
    List<_Action> actions,
    _Action preferred,
    int depth, {
    bool exact = false,
  }) {
    if (!exact) _rootImprovement = null;
    _checkTime();
    var best = preferred;
    var alpha = double.negativeInfinity;
    final count = exact ? actions.length : min(actions.length, depth <= 2 ? 20 : 14);
    var searched = 0;
    final first = actions.indexWhere((a) => a.key == preferred.key);
    for (var i = first < 0 ? 0 : -1; i < actions.length; i++) {
      if (i >= 0 && i == first) continue;
      final action = actions[i < 0 ? first : i];
      if (searched++ >= count) break;
      final score = _minimax(_play(position, action), depth - 1, alpha,
          double.infinity, exact: exact);
      if (score > alpha) {
        alpha = score;
        best = action;
      }
      if (!exact && searched > 1) _rootImprovement = best;
    }
    (exact ? _exactTable : _table)[position.hash] = _Entry(depth, alpha, 0, best.key);
    return best;
  }

  double _minimax(
    _Position position,
    int depth,
    double alpha,
    double beta, {
    required bool exact,
  }) {
    _checkTime();
    if (position.game.finished) return _evaluate(position);
    if (depth == 0) {
      if (exact) _horizons++;
      return _evaluate(position);
    }
    final table = exact ? _exactTable : _table;
    final entry = table[position.hash];
    if (entry != null && entry.depth >= depth) {
      if (entry.bound == 0 ||
          entry.bound < 0 && entry.value <= alpha ||
          entry.bound > 0 && entry.value >= beta) {
        if (entry.horizon) _horizons++;
        return entry.value;
      }
    }
    final horizonsBefore = _horizons;
    final actions = _actions(position, exact: exact);
    final maximizing = position.game.active == _player;
    var value = maximizing ? double.negativeInfinity : double.infinity;
    final a0 = alpha, b0 = beta;
    final first = entry == null ? -1 : actions.indexWhere((a) => a.key == entry.best);
    final count = exact ? actions.length : min(actions.length, depth == 1 ? 8 : 11);
    var best = actions.first.key, searched = 0;
    for (var i = first < 0 ? 0 : -1; i < actions.length && searched < count; i++) {
      if (i >= 0 && i == first) continue;
      final action = actions[i < 0 ? first : i];
      searched++;
      final score = _minimax(_play(position, action), depth - 1, alpha, beta, exact: exact);
      if (maximizing ? score > value : score < value) {
        value = score;
        best = action.key;
      }
      if (maximizing) {
        alpha = max(alpha, value);
      } else {
        beta = min(beta, value);
      }
      if (alpha >= beta) break;
    }
    if (table.length >= 24000) table.clear();
    table[position.hash] = _Entry(
      depth,
      value,
      value <= a0 ? -1 : value >= b0 ? 1 : 0,
      best,
      _horizons != horizonsBefore,
    );
    return value;
  }

  void _grow(_Node root, int cap) {
    try {
      while (_iterations < cap) {
        _checkTime();
        _sample(root, 0);
        _iterations++;
      }
    } on _SearchTimeout {
      // Completed visits are still usable for ordering.
    }
  }

  double _sample(_Node node, int depth) {
    _checkTime();
    final position = node.position;
    final double sample;
    if (position.game.finished || depth >= 32) {
      sample = _reward(position);
    } else {
      final actions = _actions(position);
      final widened = min(actions.length, 2 + (1.3 * sqrt(node.visits)).floor());
      if (node.children.length < widened) {
        final move = actions[node.children.length];
        final child = _Node(_play(position, move), move);
        final rollout = _rollout(child.position);
        child.visits = 1;
        child.value = rollout;
        node.children.add(child);
        sample = rollout;
      } else {
        final sign = position.game.active == _player ? 1 : -1;
        final logVisits = log(node.visits + 1);
        var best = double.negativeInfinity;
        var selected = node.children.first;
        for (var i = 0; i < node.children.length; i++) {
          final child = node.children[i];
          final score = sign * child.value / child.visits +
              .72 * sqrt(logVisits / child.visits) + .12 / ((i + 1) * child.visits);
          if (score > best) {
            best = score;
            selected = child;
          }
        }
        sample = _sample(selected, depth + 1);
      }
    }
    node.visits++;
    node.value += sample;
    return sample;
  }

  double _rollout(_Position position) {
    if (!position.game.finished) {
      final actions = _actions(position);
      position = _play(position, actions.first);
    }
    return _reward(position);
  }

  double _reward(_Position position) {
    final value = _evaluate(position);
    return value / (12 + value.abs());
  }
}

// Short polygons, planar faces (including outer contours), and shortest
// paths between spokes are complementary on the eight-neighbor grid. All
// are proposals only: the same native validator as live play decides legality.
class _Contours {
  _Contours(this.search, this.position)
    : _marks = List.filled(position.game.colors.length, 0),
      _parents = List.filled(position.game.colors.length, -1);

  final _HardBot search;
  final _Position position;
  final List<int> _marks, _parents;
  final _queue = <int>[];
  final _path = <int>[];
  int _stamp = 0, _steps = 0;
  Game get game => position.game;

  int _at(int from, int direction, int color) {
    final next = position.geometry.neighbor(game, from, direction);
    return next >= 0 && game.colors[next] == color ? next : -1;
  }

  void scan(
    int color,
    void Function(int? vertex, _Shape shape) found, {
    bool wide = false,
    bool exact = false,
  }) {
    final old = <int>{};
    final spokes = List<int>.filled(8, -1);
    for (var start = 0; start < game.colors.length; start++) {
      search._checkTime();
      if (position.geometry.inside[start]) continue;
      final original = game.colors[start];
      if (original != 0 && original != color) continue;
      var degree = 0;
      for (var d = 0; d < 8; d++) {
        final next = _at(start, d, color);
        spokes[d] = next;
        if (next >= 0) degree++;
      }
      if (degree < 2) continue;
      final vertex = original == 0 ? start : null;
      final seen = vertex == null ? old : <int>{};
      void emit(List<int> wall) {
        final shape = position.geometry.validate(game, wall);
        if (shape != null && seen.add(shape.key)) found(vertex, shape);
      }

      game.colors[start] = color;
      try {
        if (exact) {
          _path
            ..clear()
            ..add(start);
          _exact(start, color, vertex == null, emit);
          continue;
        }
        for (var d = 0; d < 8; d++) {
          final first = spokes[d];
          if (first < 0) continue;
          for (var e = d + 1; e < 8; e++) {
            final last = spokes[e];
            if (last < 0) continue;
            if (vertex == null && min(first, last) < start) continue;
            if (game.adjacent(first, last) && game.edgeFree(first, last)) {
              emit([start, first, last]);
            }
            for (var f = 0; f < 8; f++) {
              final middle = _at(first, f, color);
              if (middle < 0 || middle == start || middle == last ||
                  vertex == null && middle < start) {
                continue;
              }
              if (game.adjacent(middle, last) && game.edgeFree(middle, last)) {
                emit([start, first, middle, last]);
              }
            }
          }
          _face(start, d, color, 1, emit);
          if (wide) {
            _face(start, d, color, 3, emit);
            _shortest(start, first, color, spokes, d, emit);
          }
        }
      } finally {
        game.colors[start] = original;
      }
    }
  }

  int _planar(int v, int direction, int color, int diagonal) {
    final next = _at(v, direction, color);
    if (next >= 0 && direction.isOdd && direction % 4 != diagonal) {
      final sideA = _at(v, (direction + 7) & 7, color);
      if (sideA >= 0 && _at(sideA, (direction + 2) & 7, color) >= 0) return -1;
    }
    return next;
  }

  void _face(int start, int direction, int color, int diagonal,
      void Function(List<int>) emit) {
    var at = _planar(start, direction, color, diagonal);
    if (at < 0) return;
    _path
      ..clear()
      ..add(start);
    final seen = ++_stamp;
    var reverse = (direction + 4) & 7;
    while (at != start && _marks[at] != seen) {
      _marks[at] = seen;
      _path.add(at);
      for (var step = 1; step <= 8; step++) {
        final turn = (reverse + step) & 7;
        final next = _planar(at, turn, color, diagonal);
        if (next < 0) continue;
        at = next;
        reverse = (turn + 4) & 7;
        break;
      }
      if ((_path.length & 63) == 0) search._checkTime();
    }
    if (at == start && _path.length >= 3) emit(_path);
  }

  void _shortest(int start, int first, int color, List<int> spokes, int direction,
      void Function(List<int>) emit) {
    var remaining = 0;
    for (var i = direction + 1; i < 8; i++) {
      if (spokes[i] >= 0) remaining++;
    }
    if (remaining == 0) return;
    final seen = ++_stamp;
    _queue
      ..clear()
      ..add(first);
    _marks[first] = seen;
    for (var head = 0; head < _queue.length && remaining > 0; head++) {
      if ((head & 31) == 0) search._checkTime();
      final at = _queue[head];
      for (var d = 0; d < 8; d++) {
        final next = _at(at, d, color);
        if (next < 0 || next == start || _marks[next] == seen) continue;
        _marks[next] = seen;
        _parents[next] = at;
        _queue.add(next);
        for (var e = direction + 1; e < 8; e++) {
          if (spokes[e] != next) continue;
          remaining--;
          if (at != first && _parents[at] != first) {
            _path
              ..clear()
              ..add(start);
            for (var p = next; p != first; p = _parents[p]) {
              _path.add(p);
            }
            _path.add(first);
            emit(_path);
          }
          break;
        }
      }
    }
  }

  void _exact(int start, int color, bool old, void Function(List<int>) emit) {
    if ((++_steps & 63) == 0) search._checkTime();
    final at = _path.last;
    for (var d = 0; d < 8; d++) {
      final next = _at(at, d, color);
      if (next < 0 || old && next < start) continue;
      if (next == start) {
        if (_path.length >= 3 && _path[1] < at) emit(_path);
        continue;
      }
      if (_path.contains(next)) continue;
      var crossing = false;
      if (d.isOdd) {
        for (var i = 1; i < _path.length - 1; i++) {
          if (game.crosses(at, next, _path[i - 1], _path[i])) {
            crossing = true;
            break;
          }
        }
      }
      if (crossing) continue;
      _path.add(next);
      _exact(start, color, old, emit);
      _path.removeLast();
    }
  }
}
