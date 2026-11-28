import 'dart:math';

import 'package:dotwar_geometry/dotwar_geometry.dart';

part 'bot_search.dart';
part 'hybrid_bot.dart';

typedef _ValidatedWall = ({List<int> wall, List<int> captured});
typedef _BotCapture = ({
  _ValidatedWall capture,
  int area2,
  int swing,
  int taken,
});

class GameRule implements Exception {
  const GameRule(this.message);
  final String message;
  @override
  String toString() => message;
}

class Territory {
  Territory(this.player, List<int> wall, this.area2)
    : wall = List.unmodifiable(wall);
  factory Territory.fromJson(Map<String, dynamic> json) => Territory(
    json['player'] as int,
    List<int>.from(json['wall'] as List),
    json['area2'] as int,
  );
  final int player;
  final List<int> wall;
  final int area2;
  Map<String, dynamic> toJson() => {
    'player': player,
    'wall': wall,
    'area2': area2,
  };
}

class Game {
  static const defaultTurnSeconds = 30;
  static const minTurnSeconds = 5;
  static const maxTurnSeconds = 120;
  static const defaultBotThinkTime = Duration(milliseconds: 2400);

  factory Game(
    int size,
    List<String> players, {
    int active = 0,
    int turnSeconds = 0,
    Iterable<int> treasures = const [],
  }) {
    if (players.length != 2) {
      throw const GameRule('Новая партия рассчитана на двух игроков');
    }
    return Game._(
      size,
      players,
      active: active,
      turnSeconds: turnSeconds,
      treasures: treasures,
    );
  }

  Game._(
    this.size,
    List<String> players, {
    required this.active,
    required this.turnSeconds,
    required Iterable<int> treasures,
  }) : players = List.unmodifiable(players),
       colors = List.filled((size + 1) * (size + 1), 0) {
    if (size < 4 || size > 20 || players.length < 2 || players.length > 3) {
      throw const GameRule('Недопустимый размер поля или число игроков');
    }
    if (!validTurnSeconds(turnSeconds)) {
      throw const GameRule('Выберите время хода от 5 до 120 секунд');
    }
    this.treasures = List.unmodifiable(treasures);
    restartClock();
  }

  factory Game.withTreasures(
    int size,
    List<String> players, {
    int active = 0,
    int turnSeconds = 0,
    Random? random,
  }) => Game(
    size,
    players,
    active: active,
    turnSeconds: turnSeconds,
    treasures: _randomCells(size, random),
  );

  static Iterable<int> _randomCells(int size, Random? random) sync* {
    final rng = random ?? Random();
    final selected = <int>{};
    final count = max(1, size * size ~/ 10);
    while (selected.length < count) {
      final cell = rng.nextInt(size * size);
      if (selected.add(cell)) yield cell;
    }
  }

  static bool validTurnSeconds(int value) =>
      value == 0 || value >= minTurnSeconds && value <= maxTurnSeconds;

  factory Game.fromJson(Map<String, dynamic> json) {
    // Old match records may still contain a third player.
    final game = Game._(
      json['size'] as int,
      List<String>.from(json['players'] as List),
      active: json['active'] as int,
      turnSeconds: json['turnSeconds'] as int? ?? 0,
      treasures: (json['treasures'] as List?)?.cast<int>() ?? const [],
    );
    game.colors.setAll(0, List<int>.from(json['colors'] as List));
    game.territories.addAll(
      (json['territories'] as List).map(
        (v) => Territory.fromJson(Map<String, dynamic>.from(v as Map)),
      ),
    );
    game.moves.addAll(
      (json['moves'] as List).map((v) => Map<String, dynamic>.from(v as Map)),
    );
    game.path.addAll(List<int>.from(json['path'] as List));
    game.placed = json['placed'] as int?;
    game.bonusTurn = json['bonusTurn'] == true;
    game.endRequestedBy = json['endRequestedBy'] as int?;
    game.finished = json['finished'] == true;
    game.finishReason = json['finishReason'] as String?;
    game.turnDeadline = json['turnDeadline'] as int?;
    return game;
  }

  final int size;
  final int turnSeconds;
  int? turnDeadline;
  final List<String> players;
  // Row-major cell IDs, not vertex IDs.
  late final List<int> treasures;
  final List<int> colors;
  final territories = <Territory>[];
  final moves = <Map<String, dynamic>>[];
  final path = <int>[];
  int active;
  int? placed;
  bool bonusTurn = false;
  int? endRequestedBy;
  bool finished = false;
  String? finishReason;

  int get stride => size + 1;
  int get turnColor => active + 1;
  int x(int id) => id % stride;
  int y(int id) => id ~/ stride;
  List<int> get scores2 => List.generate(
    players.length,
    (p) =>
        territories.where((t) => t.player == p).fold(0, (v, t) => v + t.area2),
  );
  List<int> get winners {
    final scores = scores2;
    final top = scores.reduce(max);
    return [
      for (var i = 0; i < scores.length; i++)
        if (scores[i] == top) i,
    ];
  }

  Map<String, dynamic> toJson() => {
    'size': size,
    'players': players,
    if (treasures.isNotEmpty) 'treasures': treasures,
    'colors': colors,
    'territories': territories.map((t) => t.toJson()).toList(),
    'moves': moves,
    'path': path,
    'active': active,
    'placed': placed,
    'bonusTurn': bonusTurn,
    'endRequestedBy': endRequestedBy,
    'finished': finished,
    'finishReason': finishReason,
    if (turnSeconds > 0) 'turnSeconds': turnSeconds,
    if (turnDeadline != null) 'turnDeadline': turnDeadline,
  };

  void restartClock([DateTime? now]) {
    turnDeadline = finished || turnSeconds == 0
        ? null
        : (now ?? DateTime.now()).millisecondsSinceEpoch + turnSeconds * 1000;
  }

  int? secondsRemaining(DateTime now) {
    final deadline = turnDeadline;
    if (deadline == null || finished) return null;
    return max(0, (deadline - now.millisecondsSinceEpoch + 999) ~/ 1000);
  }

  bool expireTurn(DateTime now) {
    if (secondsRemaining(now) != 0) return false;
    endRequestedBy = null;
    cancel();
    record('Пропуск по времени', 'Время вышло', 0, null);
    complete(extra: false, now: now);
    return true;
  }

  void finishDemo() {
    if (finished) return;
    endRequestedBy = null;
    cancel();
    finished = true;
    bonusTurn = false;
    finishReason = 'Демонстрация остановлена';
    turnDeadline = null;
  }

  bool adjacent(int a, int b) =>
      a != b && (x(a) - x(b)).abs() <= 1 && (y(a) - y(b)).abs() <= 1;

  Iterable<int> neighbors(int id) sync* {
    for (var yy = max(0, y(id) - 1); yy <= min(size, y(id) + 1); yy++) {
      for (var xx = max(0, x(id) - 1); xx <= min(size, x(id) + 1); xx++) {
        final neighbor = yy * stride + xx;
        if (neighbor != id) yield neighbor;
      }
    }
  }

  // Coordinates are scaled by four, so diagonal half-edges are sampled exactly.
  bool strictlyInside(int px, int py, List<int> wall) {
    var inside = false;
    for (var i = 0; i < wall.length; i++) {
      final a = wall[i], b = wall[(i + 1) % wall.length];
      final ax = x(a) * 4, ay = y(a) * 4, bx = x(b) * 4, by = y(b) * 4;
      final cross = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
      if (cross == 0 &&
          px >= min(ax, bx) &&
          px <= max(ax, bx) &&
          py >= min(ay, by) &&
          py <= max(ay, by))
        return false;
      if ((ay > py) != (by > py) && (cross > 0) == (by > ay)) inside = !inside;
    }
    return inside;
  }

  bool insideTerritory(int id) =>
      territories.any((t) => strictlyInside(x(id) * 4, y(id) * 4, t.wall));
  bool available(int id) => colors[id] == 0 && !insideTerritory(id);

  bool edgeFree(int a, int b) {
    for (final t in territories) {
      final ax = x(a), bx = x(b), ay = y(a), by = y(b);
      if (strictlyInside(3 * ax + bx, 3 * ay + by, t.wall) ||
          strictlyInside(ax + 3 * bx, ay + 3 * by, t.wall))
        return false;
    }
    return true;
  }

  bool crosses(int a, int b, int c, int d) {
    if (a == c || a == d || b == c || b == d) return false;
    return x(a) != x(b) &&
        y(a) != y(b) &&
        x(c) != x(d) &&
        y(c) != y(d) &&
        x(a) + x(b) == x(c) + x(d) &&
        y(a) + y(b) == y(c) + y(d);
  }

  void checkTurn() {
    if (finished) throw const GameRule('Партия уже завершена');
    if (endRequestedBy != null)
      throw const GameRule('Сначала ответьте на предложение завершить игру');
  }

  void tap(int id) {
    checkTurn();
    if (id < 0 || id >= colors.length) {
      throw const GameRule('Точка за пределами поля');
    }
    if (colors[id] == 0) {
      if (insideTerritory(id)) {
        throw const GameRule('Точка внутри захваченной территории');
      }
      // Until confirmed, a player can move the one provisional point.
      if (placed case final int previous) colors[previous] = 0;
      colors[id] = turnColor;
      placed = id;
      path
        ..clear()
        ..add(id);
      return;
    }
    if (colors[id] != turnColor) {
      throw const GameRule('Выберите свободное пересечение или свою точку');
    }
    if (path.isEmpty) {
      if (insideTerritory(id)) {
        throw const GameRule('Точка внутри захваченной территории');
      }
      path.add(id);
      return;
    }
    if (id == path.first && path.length == 1) {
      if (placed != null) {
        pass();
      } else {
        path.clear();
      }
      return;
    }
    if (id == path.first && path.length == 2) {
      path.removeLast();
      return;
    }
    if (id != path.first && path.contains(id)) {
      final index = path.indexOf(id);
      path.removeRange(index + 1, path.length);
      return;
    }
    if (id != path.first && !adjacent(path.last, id) && !insideTerritory(id)) {
      cancel();
      path.add(id);
      return;
    }
    if (!adjacent(path.last, id)) {
      throw const GameRule('Выберите соседнюю точку');
    }
    if (!edgeFree(path.last, id)) {
      throw const GameRule('Нельзя вести стену внутри территории');
    }
    if (id == path.first) {
      if (path.length < 3)
        throw const GameRule('Для замыкания нужны три точки');
      capture(List.of(path));
      return;
    }
    for (var i = 1; i < path.length; i++) {
      if (crosses(path.last, id, path[i - 1], path[i]))
        throw const GameRule('Стена не должна пересекаться');
    }
    path.add(id);
  }

  void cancel() {
    checkTurn();
    final p = placed;
    if (p != null) colors[p] = 0;
    path.clear();
    placed = null;
  }

  _ValidatedWall? _checkDraftWall() {
    if (path.length < 3 || !adjacent(path.last, path.first)) return null;
    final result = _validate(path);
    return result.error == null
        ? (wall: List.of(path), captured: result.captured)
        : null;
  }

  List<int>? get closablePath => _checkDraftWall()?.wall;

  void pass({bool automatic = true, bool grantBonus = true}) {
    checkTurn();
    final p = placed;
    final capture =
        _checkDraftWall() ??
        (automatic && p != null ? _findNewCycle(p)?.capture : null);
    if (capture != null) {
      _commitCapture(capture, grantBonus: grantBonus);
      return;
    }
    if (p == null) {
      if (bonusTurn) {
        record('Пропуск', 'Дополнительный ход пропущен', 0, null);
        complete(extra: false);
        return;
      }
      throw const GameRule('Поставьте точку или замкните стену');
    }
    final allies = neighbors(p).where((i) => colors[i] == turnColor).length;
    record('Точка', allies >= 1 ? 'Хороший ход' : 'Плохой ход', 0, p);
    complete(extra: false);
  }

  ({String? error, List<int> captured}) _validate(List<int> wall) =>
      validateBoundary(
        size,
        colors,
        territories.map((t) => t.wall).toList(),
        wall,
      );

  int _captureGain(int area2, List<int> enclosed) {
    for (final index in enclosed) {
      final territory = territories[index];
      if (territory.player == active) area2 -= territory.area2;
    }
    return area2;
  }

  void capture(List<int> wall, {bool grantBonus = true}) {
    checkTurn();
    final bounding = _validate(wall);
    if (bounding.error case final String error) throw GameRule(error);
    _commitCapture((
      wall: wall,
      captured: bounding.captured,
    ), grantBonus: grantBonus);
  }

  void _commitCapture(_ValidatedWall capture, {required bool grantBonus}) {
    final territory = Territory(active, capture.wall, _area2(capture.wall));
    final gained = _captureGain(territory.area2, capture.captured);
    final taken = _applyCapture(territory, capture.captured);
    record(
      'Захват',
      gained >= 6 || taken >= 2 ? 'Замечательный ход' : 'Хороший ход',
      gained,
      placed,
      taken: taken,
      capture: (territory: territory, removed: capture.captured),
    );
    // A capture during the bonus still counts, but cannot start another bonus.
    complete(extra: grantBonus && !bonusTurn);
  }

  int _applyCapture(Territory territory, List<int> removed) {
    final taken = _enclosedPoints(
      territory.wall,
      territory.player + 1,
      claim: true,
    );
    for (final index in removed.reversed) {
      territories.removeAt(index);
    }
    territories.add(territory);
    return taken;
  }

  int _enclosedPoints(List<int> wall, int color, {bool claim = false}) {
    var left = size, top = size, right = 0, bottom = 0;
    for (final point in wall) {
      final column = x(point), row = y(point);
      left = min(left, column);
      right = max(right, column);
      top = min(top, row);
      bottom = max(bottom, row);
    }
    var taken = 0;
    for (var row = top + 1; row < bottom; row++) {
      for (var column = left + 1; column < right; column++) {
        final id = row * stride + column;
        if (colors[id] != 0 &&
            colors[id] != color &&
            strictlyInside(column * 4, row * 4, wall)) {
          if (claim) colors[id] = color;
          taken++;
        }
      }
    }
    return taken;
  }

  int _area2(List<int> wall) {
    var area2 = 0;
    var left = size, top = size, right = 0, bottom = 0;
    for (var i = 0; i < wall.length; i++) {
      final a = wall[i], b = wall[(i + 1) % wall.length];
      final column = x(a), row = y(a);
      area2 += column * y(b) - x(b) * row;
      left = min(left, column);
      right = max(right, column);
      top = min(top, row);
      bottom = max(bottom, row);
    }
    area2 = area2.abs();
    for (final cell in treasures) {
      final column = cell % size, row = cell ~/ size;
      if (column < left || column >= right || row < top || row >= bottom) {
        continue;
      }
      final cellLeft = 4 * column, midY = 4 * row + 2;
      // These samples straddle either diagonal. A legal wall covers zero,
      // one or both: add 0, 1.5 or 4 to the geometric area respectively.
      final a = strictlyInside(cellLeft + 1, midY, wall);
      final b = strictlyInside(cellLeft + 3, midY, wall);
      if (a || b) area2 += a && b ? 8 : 3;
    }
    return area2;
  }

  List<double> get evaluation {
    final area = scores2;
    final counts = List.generate(
      players.length,
      (p) => colors.where((c) => c == p + 1).length,
    );
    final raw = List.generate(
      players.length,
      (p) => 12.0 + area[p] * 5 + counts[p] * 0.6,
    );
    final sum = raw.reduce((a, b) => a + b);
    return raw.map((v) => v / sum).toList();
  }

  void record(
    String action,
    String quality,
    int gained2,
    int? vertex, {
    int taken = 0,
    ({Territory territory, List<int> removed})? capture,
  }) {
    moves.add({
      'player': active,
      'action': action,
      'quality': quality,
      'gained2': gained2,
      'vertex': vertex,
      'taken': taken,
      if (capture != null) ...{
        'wall': capture.territory.wall,
        'area2': capture.territory.area2,
        'removed': capture.removed,
      },
      'evaluation': evaluation,
      'scores2': scores2,
    });
  }

  void complete({required bool extra, DateTime? now}) {
    _completeTurn(
      extra: extra,
      hasAvailable: Iterable<int>.generate(colors.length).any(available),
      now: now,
    );
  }

  void _completeTurn({
    required bool extra,
    required bool hasAvailable,
    DateTime? now,
  }) {
    path.clear();
    placed = null;
    bonusTurn = extra;
    if (!hasAvailable) {
      finished = true;
      bonusTurn = false;
      finishReason = 'Нет свободных пересечений';
    } else if (!extra) {
      active = (active + 1) % players.length;
    }
    restartClock(now);
  }

  void proposeEnd(int player) {
    if (finished || endRequestedBy != null)
      throw const GameRule('Завершение уже предложено');
    endRequestedBy = player;
  }

  void answerEnd(int player, bool accept) {
    if (finished || endRequestedBy == null || endRequestedBy == player)
      throw const GameRule('Ответить должен соперник');
    endRequestedBy = null;
    if (!accept) return;
    cancel();
    bonusTurn = false;
    finished = true;
    finishReason = 'По согласию игроков';
    turnDeadline = null;
  }

  List<int>? findNewCycle(int start) => _findNewCycle(start)?.capture.wall;

  // Removing the new point reduces cycle search to paths between pairs of
  // its neighbors. BFS finds long, sparse contours without a depth limit.
  _BotCapture? _findNewCycle(
    int start, {
    _BotPosition? position,
    int? player,
    _ContourSearch search = _ContourSearch.shortest,
    _BotCapture? best,
    void Function(List<int>)? visitWall,
  }) {
    final owner = player ?? active;
    final color = owner + 1;
    final links = <int, List<int>>{};
    List<int> edges(int id) =>
        position?.links(id, color) ??
        links.putIfAbsent(
          id,
          () => neighbors(id)
              .where((next) => colors[next] == color && edgeFree(id, next))
              .toList(),
        );
    final around = edges(start);
    if (around.length < 2) return null;
    final oldWalls = position?.walls ?? territories.map((t) => t.wall).toList();
    void consider(List<int> wall, {bool simple = false}) {
      if (visitWall != null) {
        visitWall(wall);
        return;
      }
      final result = simple && oldWalls.isEmpty
          ? (error: null, captured: const <int>[])
          : validateBoundary(size, colors, oldWalls, wall);
      if (result.error != null) return;
      final area2 = _area2(wall);
      var swing = area2;
      for (final index in result.captured) {
        final territory = territories[index];
        if (territory.player == owner) {
          swing -= territory.area2;
        } else if (position != null) {
          swing += territory.area2;
        }
      }
      if (swing <= 0 || swing < (best?.swing ?? 0)) return;
      final taken = position == null ? 0 : _enclosedPoints(wall, color);
      final previous = best;
      if (previous == null ||
          swing > previous.swing ||
          (swing == previous.swing && taken > previous.taken)) {
        best = (
          capture: (wall: wall, captured: result.captured),
          area2: area2,
          swing: swing,
          taken: taken,
        );
      }
    }

    if (search == _ContourSearch.local) {
      for (final wall in position!.localWalls(start, color)) {
        consider(wall, simple: true);
      }
      return best;
    }
    if (search == _ContourSearch.perimeter) {
      for (final wall in position!.perimeterWalls(start, color)) {
        consider(wall, simple: true);
      }
      return best;
    }
    final parents = List<int>.filled(colors.length, -1);
    final queue = <int>[];
    bool diagonal(int a, int b) => x(a) != x(b) && y(a) != y(b);
    final clock = position?.budget;
    for (final diagonalAllowed in [false, true]) {
      final eligible = diagonalAllowed
          ? around
          : around.where((point) => !diagonal(start, point)).toList();
      for (var i = 0; i + 1 < eligible.length; i++) {
        final first = eligible[i];
        for (var j = i + 1; j < eligible.length; j++) {
          if (clock?.exhausted == true) return best;
          final last = eligible[j];
          parents.fillRange(0, parents.length, -1);
          parents[first] = first;
          queue
            ..clear()
            ..add(first);
          for (var head = 0; head < queue.length && parents[last] < 0; head++) {
            final at = queue[head];
            for (final next in edges(at)) {
              if (next == start ||
                  (!diagonalAllowed && diagonal(at, next)) ||
                  parents[next] >= 0 ||
                  crosses(at, next, start, first) ||
                  crosses(at, next, start, last)) {
                continue;
              }
              parents[next] = at;
              queue.add(next);
            }
          }
          if (parents[last] < 0) continue;
          final wall = [last];
          var hasDiagonal = diagonal(start, first) || diagonal(start, last);
          while (wall.last != first) {
            final previous = parents[wall.last];
            hasDiagonal = hasDiagonal || diagonal(wall.last, previous);
            wall.add(previous);
          }
          // With the same neighbor order, an orthogonal path selected by the
          // diagonal search has already been checked in the first pass.
          if (diagonalAllowed && !hasDiagonal) continue;
          wall.add(start);
          consider(wall);
        }
      }
    }
    return best;
  }

  void playBot(
    int level,
    Random random, {
    required int player,
    bool grantBonus = true,
    Duration thinkTime = defaultBotThinkTime,
  }) {
    checkTurn();
    if (active != player || placed != null || path.isNotEmpty) {
      throw const GameRule('Сейчас не ход бота');
    }
    if (expireTurn(DateTime.now())) return;
    final limit = switch (level) {
      0 => const Duration(milliseconds: 15),
      1 => const Duration(milliseconds: 60),
      _ => thinkTime,
    };
    final clock = _BotBudget(
      turnDeadline,
      limit < thinkTime ? limit : thinkTime,
    );
    if (level >= 2) {
      final move = _HybridSearch(this, clock, grantBonus).choose();
      if (expireTurn(DateTime.now())) return;
      if (move == null) {
        complete(extra: false);
        return;
      }
      if (move.point == null && move.capture == null) {
        pass(automatic: false, grantBonus: false);
        return;
      }
      if (move.point case final int point) tap(point);
      if (move.capture case final capture?) {
        this.capture(capture.capture.wall, grantBonus: grantBonus);
      } else {
        pass(automatic: false, grantBonus: false);
      }
      return;
    }
    final choices = Iterable<int>.generate(
      colors.length,
    ).where(available).toList()..shuffle(random);
    if (choices.isEmpty) {
      if (!expireTurn(DateTime.now())) complete(extra: false);
      return;
    }
    final move = clock.exhausted
        ? (point: choices.first, capture: null)
        : _BotSearch(
            this,
            choices,
            clock,
          ).choose(level: level, random: random, grantBonus: grantBonus);
    if (expireTurn(DateTime.now())) return;
    if (move.point case final int point) tap(point);
    final capture = move.capture?.capture;
    if (capture == null) {
      pass(automatic: false, grantBonus: false);
    } else {
      _commitCapture(capture, grantBonus: grantBonus);
    }
  }
}

class GameReplay {
  GameReplay(this._source)
    : exact = !_source.moves.any(
        (move) => move['action'] == 'Захват' && !_hasCapture(move),
      ) {
    reset();
  }

  final Game _source;
  final bool exact;
  late Game _position;
  int _step = 0;

  static bool _hasCapture(Map<String, dynamic> move) => switch (move) {
    {'wall': List(), 'area2': int(), 'removed': List()} => true,
    {'territory': {'wall': List(), 'area2': int(), 'player': int()}} => true,
    _ => false,
  };

  int get step => _step;
  Game get position => _step == _source.moves.length ? _source : _position;

  void reset() {
    _step = 0;
    _position = Game._(
      _source.size,
      _source.players,
      active: _source.moves.isEmpty
          ? _source.active
          : _source.moves.first['player'] as int,
      treasures: _source.treasures,
      turnSeconds: _source.turnSeconds,
    )..turnDeadline = null;
  }

  void next() {
    if (_step >= _source.moves.length) return;
    final move = _source.moves[_step++];
    if (_step == _source.moves.length) return;
    final player = move['player'] as int;
    if (move['vertex'] case final int vertex) {
      _position.colors[vertex] = player + 1;
    }
    if (exact && move['action'] == 'Захват') {
      if (move case {
        'wall': final List wall,
        'area2': final int area2,
        'removed': final List removed,
      }) {
        _position._applyCapture(
          Territory(player, wall.cast<int>(), area2),
          removed.cast<int>(),
        );
      } else if (move['territory'] case final Map<String, dynamic> saved) {
        // Older R archives identify replaced walls by their serialized path.
        final replaced =
            (move['replacedWalls'] as List?)?.cast<String>() ?? const [];
        _position._applyCapture(Territory.fromJson(saved), [
          for (final (index, territory) in _position.territories.indexed)
            if (replaced.contains(territory.wall.join(','))) index,
        ]);
      }
    }
    _position.moves.add(move);
    _position.active = _source.moves[_step]['player'] as int;
    _position.bonusTurn = _position.active == player;
  }
}

String formatArea(int area2) =>
    area2.isEven ? '${area2 ~/ 2}' : '${area2 ~/ 2},5';
