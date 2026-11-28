part of 'game.dart';

class _BotBudget {
  _BotBudget(int? deadline, Duration thinkTime)
    : _micros = deadline == null
          ? thinkTime.inMicroseconds
          : min(
              thinkTime.inMicroseconds,
              deadline * 1000 - DateTime.now().microsecondsSinceEpoch - 30000,
            );

  final int _micros;
  final _watch = Stopwatch()..start();

  bool get exhausted => _watch.elapsedMicroseconds >= _micros;
  bool get canDeepen => _watch.elapsedMicroseconds * 3 < _micros * 2;
  int get elapsed => _watch.elapsedMicroseconds;
  int get limit => max(0, _micros);
}

enum _ContourSearch { local, shortest, perimeter }

typedef _BotMove = ({int? point, _BotCapture? capture});

// Each position reuses its legal links for every candidate contour. A quiet
// move changes the colors but can reuse all the geometry of the parent.
class _BotPosition {
  _BotPosition(
    this.game,
    this.budget, {
    _BotPosition? parent,
    bool quiet = false,
  }) : neighbors =
           parent?.neighbors ??
           List.generate(
             game.colors.length,
             (id) => game.neighbors(id).toList(),
           ),
       walls = quiet
           ? parent!.walls
           : game.territories.map((t) => t.wall).toList(),
       _freeEdges = quiet ? parent!._freeEdges : {},
       _colors = List.of(game.colors),
       _links = List.generate(
         game.players.length,
         (_) => List<List<int>?>.filled(game.colors.length, null),
       );

  final Game game;
  final _BotBudget budget;
  final List<List<int>> neighbors;
  final List<List<int>> walls;
  final Map<int, bool> _freeEdges;
  final List<int> _colors;
  final List<List<List<int>?>> _links;

  bool edge(int a, int b) =>
      walls.isEmpty ||
      _freeEdges.putIfAbsent(
        min(a, b) * _colors.length + max(a, b),
        () => game.edgeFree(a, b),
      );

  List<int> links(int id, int color) => _links[color - 1][id] ??= [
    for (final next in neighbors[id])
      if (_colors[next] == color && edge(id, next)) next,
  ];

  Iterable<List<int>> localWalls(int start, int color) sync* {
    final around = links(start, color);
    for (var i = 0; i < around.length; i++) {
      final first = around[i];
      for (var j = i + 1; j < around.length && !budget.exhausted; j++) {
        final last = around[j];
        if (game.adjacent(first, last) && edge(first, last)) {
          yield [start, first, last];
        }
        for (final middle in links(first, color)) {
          if (middle != start &&
              game.adjacent(middle, last) &&
              edge(middle, last) &&
              !game.crosses(start, first, middle, last) &&
              !game.crosses(first, middle, last, start)) {
            yield [start, first, middle, last];
          }
        }
      }
    }
  }

  // Walk planar faces. At a crossing, try each diagonal in a separate graph
  // so the outer boundary can include either slope without intersecting itself.
  Iterable<List<int>> perimeterWalls(
    int start,
    int color, {
    bool Function()? keepSearching,
  }) sync* {
    bool withinBudget() => keepSearching?.call() ?? budget.canDeepen;
    int direction(int from, int to) {
      final dx = game.x(to) - game.x(from);
      final dy = game.y(to) - game.y(from);
      if (dy == 0) return dx > 0 ? 0 : 4;
      if (dx == 0) return dy > 0 ? 2 : 6;
      return dy > 0 ? (dx > 0 ? 1 : 3) : (dx > 0 ? 7 : 5);
    }

    bool belongs(int point) => point == start || _colors[point] == color;
    bool usable(int a, int b, int heading, int variant) {
      if (heading.isEven) return true;
      if (variant == 0) return false;
      if ((heading & 3) == variant) return true;
      final c = game.y(a) * game.stride + game.x(b);
      final d = game.y(b) * game.stride + game.x(a);
      return !belongs(c) || !belongs(d) || !edge(c, d);
    }

    for (final variant in [0, 1, 3]) {
      if (!withinBudget()) return;
      final around = links(
        start,
        color,
      ).where((p) => usable(start, p, direction(start, p), variant)).toSet();
      if (around.length < 2) continue;
      for (final first in around) {
        final wall = [start, first];
        final indices = {start: 0, first: 1};
        var previous = start;
        var at = first;
        for (
          var step = 0;
          step < _colors.length * 8 && withinBudget();
          step++
        ) {
          final reverse = direction(at, previous);
          var next = previous;
          var turn = 8;
          for (final candidate in links(at, color)) {
            final heading = direction(at, candidate);
            if (!usable(at, candidate, heading, variant)) continue;
            final angle = (heading - reverse + 7) & 7;
            if (angle < turn) {
              turn = angle;
              next = candidate;
            }
          }
          if (around.contains(at) &&
              ((direction(at, start) - reverse + 7) & 7) < turn) {
            next = start;
          }
          if (next == start) {
            if (wall.length >= 3) yield wall;
            break;
          }
          final index = indices[next];
          if (index == null) {
            indices[next] = wall.length;
            wall.add(next);
          } else {
            while (wall.length > index + 1) {
              indices.remove(wall.removeLast());
            }
          }
          previous = at;
          at = next;
        }
      }
    }
  }

  _BotCapture? captureAt(
    int point,
    int color, {
    _ContourSearch search = _ContourSearch.shortest,
    _BotCapture? best,
  }) {
    if (budget.exhausted || links(point, color).length < 2) return best;
    final previous = game.colors[point];
    game.colors[point] = color;
    try {
      return game._findNewCycle(
        point,
        position: this,
        player: color - 1,
        search: search,
        best: best,
      );
    } finally {
      game.colors[point] = previous;
    }
  }
}

class _BotSearch {
  _BotSearch(Game game, this.choices, this.budget)
    : root = _BotPosition(game, budget),
      color = game.turnColor,
      opponent = (game.active + 1) % game.players.length + 1;

  final _BotPosition root;
  final List<int> choices;
  final _BotBudget budget;
  final int color, opponent;

  static double _value(_BotCapture? capture) =>
      capture == null ? 0 : capture.swing * 8.0 + capture.taken * 0.45;

  _BotMove choose({
    required int level,
    required Random random,
    required bool grantBonus,
  }) {
    final game = root.game;
    final own = <int, _BotCapture>{};
    final enemy = <int, _BotCapture>{};
    for (final point in choices) {
      if (budget.exhausted) break;
      if (root.captureAt(point, color, search: _ContourSearch.local)
          case final capture?) {
        own[point] = capture;
      }
      if (level > 0) {
        if (root.captureAt(point, opponent, search: _ContourSearch.local)
            case final capture?) {
          enemy[point] = capture;
        }
      }
    }

    final treasurePressure = List<int>.filled(game.colors.length, 0);
    for (final cell in game.treasures) {
      if (cell < 0 || cell >= game.size * game.size) continue;
      final corner = cell ~/ game.size * game.stride + cell % game.size;
      for (final point in [
        corner,
        corner + 1,
        corner + game.stride,
        corner + game.stride + 1,
      ]) {
        treasurePressure[point]++;
      }
    }
    final scores = List<double>.filled(game.colors.length, 0);
    final available = choices.toSet();
    for (final point in choices) {
      final allies = root.links(point, color).length;
      var extensions = 0;
      var forks = 0;
      for (final next in root.neighbors[point]) {
        if (!available.contains(next) || !root.edge(point, next)) continue;
        final support = root.links(next, color);
        if (support.isNotEmpty) extensions++;
        if (support.any(
          (ally) => game.adjacent(ally, point) && root.edge(ally, point),
        )) {
          forks++;
        }
      }
      final fromCenter =
          (game.x(point) - game.size / 2).abs() +
          (game.y(point) - game.size / 2).abs();
      scores[point] =
          min(allies, 3) * .55 +
          extensions * .12 +
          min(forks, 4) * .28 +
          min(treasurePressure[point], 2) * .65 -
          fromCenter * .09;
      if (budget.exhausted) break;
    }
    double rank(int point) => scores[point] + _value(own[point]);
    choices.sort((a, b) => rank(b).compareTo(rank(a)));
    if (level == 0) {
      final candidates = choices
          .where((point) => own.isEmpty || own.containsKey(point))
          .take(4)
          .toList();
      final point = candidates[random.nextInt(candidates.length)];
      return (point: point, capture: own[point]);
    }

    void examine(
      int point,
      int owner,
      Map<int, _BotCapture> captures,
      _ContourSearch search,
    ) {
      final result = root.captureAt(
        point,
        owner,
        search: search,
        best: captures[point],
      );
      if (result != null) captures[point] = result;
    }

    // Score local closures across the board first, then invest the remaining
    // time in long paths, threats and the best upcoming replies.
    for (final point in choices) {
      if (!budget.canDeepen) break;
      examine(point, color, own, _ContourSearch.shortest);
      examine(point, opponent, enemy, _ContourSearch.shortest);
    }

    _BotCapture? existing;
    if (level >= 2) {
      for (final point in choices) {
        if (!budget.canDeepen) break;
        examine(point, color, own, _ContourSearch.perimeter);
        examine(point, opponent, enemy, _ContourSearch.perimeter);
      }
      for (
        var point = 0;
        point < game.colors.length && budget.canDeepen;
        point++
      ) {
        if (game.colors[point] != color) continue;
        existing = root.captureAt(
          point,
          color,
          search: _ContourSearch.perimeter,
          best: existing,
        );
      }
    }

    final threats = _strongest(enemy);
    final moves = <_BotMove>[
      for (final point in choices) (point: point, capture: own[point]),
      if (existing != null) (point: null, capture: existing),
    ];
    double placementValue(_BotMove move) =>
        move.point == null ? -2.0 : scores[move.point!];
    double immediate(_BotMove move) =>
        _value(move.capture) +
        placementValue(move) -
        _value(_otherThan(threats, move.point)?.capture) * .9;
    moves.sort((a, b) => immediate(b).compareTo(immediate(a)));
    var best = moves.first;
    if (level == 1) return best;
    double? bestScore;
    final extra = grantBonus && !game.bonusTurn;
    for (final move in moves.take(10)) {
      if (budget.exhausted) break;
      final score =
          _lookAhead(move, own, enemy, extra: extra) + placementValue(move);
      if (budget.exhausted) break;
      if (bestScore == null || score > bestScore) {
        best = move;
        bestScore = score;
      }
    }
    return best;
  }

  List<({int point, _BotCapture capture})> _strongest(
    Map<int, _BotCapture> captures,
  ) => [
    for (final entry in captures.entries)
      (point: entry.key, capture: entry.value),
  ]..sort((a, b) => _value(b.capture).compareTo(_value(a.capture)));

  _BotMove? _otherThan(List<_BotMove> moves, int? point) {
    if (moves.isEmpty) return null;
    if (moves.first.point != point) return moves.first;
    return moves.length > 1 ? moves[1] : null;
  }

  double _lookAhead(
    _BotMove move,
    Map<int, _BotCapture> own,
    Map<int, _BotCapture> enemy, {
    required bool extra,
  }) {
    final game = root.game;
    final after = Game._(
      game.size,
      game.players,
      active: game.active,
      turnSeconds: 0,
      treasures: game.treasures,
    );
    after.colors.setAll(0, game.colors);
    final origin = move.point;
    if (origin != null) after.colors[origin] = color;
    after.territories.addAll(game.territories);
    final capture = move.capture;
    if (capture != null) {
      final wall = capture.capture.wall;
      after._applyCapture(
        Territory(game.active, wall, capture.area2),
        capture.capture.captured,
      );
    }
    final position = _BotPosition(
      after,
      budget,
      parent: root,
      quiet: capture == null,
    );
    final open = [
      for (final p in choices)
        if (p != move.point && (capture == null || after.available(p))) p,
    ];
    if (open.isEmpty) return _value(capture);

    final plans = capture == null
        ? (Map.of(own)..remove(move.point))
        : <int, _BotCapture>{};
    final replies = capture == null
        ? (Map.of(enemy)..remove(move.point))
        : <int, _BotCapture>{};
    // A quiet move leaves existing contours intact. Recheck nearby points for
    // new threats, and rebuild both sides' threats after a territory changes.
    for (final point in open) {
      if (budget.exhausted) break;
      final nearby =
          origin != null &&
          (game.x(point) - game.x(origin)).abs() <= 2 &&
          (game.y(point) - game.y(origin)).abs() <= 2;
      if (capture != null || nearby) {
        final plan = position.captureAt(point, color);
        if (_value(plan) > _value(plans[point])) plans[point] = plan!;
      }
      if (capture != null) {
        if (position.captureAt(point, opponent) case final reply?) {
          replies[point] = reply;
        }
      }
    }
    final next = _strongest(plans);
    final response = _strongest(replies);
    final attack = _value(next.firstOrNull?.capture);
    final danger = _value(response.firstOrNull?.capture);
    if (capture != null && extra)
      return _value(capture) + .8 * attack - .65 * danger;

    // The opponent can take their best capture or occupy the one vertex our
    // best plan needs. Two separate threats survive a single blocking move.
    final afterBlock = _value(next.skip(1).firstOrNull?.capture) * .7;
    var underAttack = attack * .7 - danger;
    for (final reply in response.take(4)) {
      if (budget.exhausted) break;
      final wall = reply.capture.capture.wall;
      final surviving = next
          .where(
            (plan) =>
                plan.point != reply.point &&
                ![plan.point, ...plan.capture.capture.wall].any(
                  (point) => after.strictlyInside(
                    after.x(point) * 4,
                    after.y(point) * 4,
                    wall,
                  ),
                ),
          )
          .firstOrNull;
      final bonus = _value(_otherThan(response, reply.point)?.capture);
      underAttack = min(
        underAttack,
        .7 * _value(surviving?.capture) - _value(reply.capture) - .35 * bonus,
      );
    }
    return _value(capture) + min(afterBlock, underAttack) + attack * .13;
  }
}
