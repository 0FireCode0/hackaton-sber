import 'dart:math';

import 'package:dotwar_geometry/dotwar_geometry.dart';

typedef _ValidatedWall = ({List<int> wall, List<int> captured});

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
  factory Game(int size, List<String> players, {int active = 0}) {
    if (players.length != 2) {
      throw const GameRule('Новая партия рассчитана на двух игроков');
    }
    return Game._(size, players, active: active);
  }

  Game._(this.size, List<String> players, {required this.active})
    : players = List.unmodifiable(players),
      colors = List.filled((size + 1) * (size + 1), 0) {
    if (size < 4 || size > 20 || players.length < 2 || players.length > 3) {
      throw const GameRule('Недопустимый размер поля или число игроков');
    }
  }

  factory Game.fromJson(Map<String, dynamic> json) {
    // Old match records may still contain a third player.
    final game = Game._(
      json['size'] as int,
      List<String>.from(json['players'] as List),
      active: json['active'] as int,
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
    return game;
  }

  final int size;
  final List<String> players;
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
  };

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
        _checkDraftWall() ?? (automatic && p != null ? _findNewCycle(p) : null);
    if (capture != null) {
      _applyCapture(capture, grantBonus: grantBonus);
      return;
    }
    if (p == null) {
      if (bonusTurn) {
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
  void capture(List<int> wall, {bool grantBonus = true}) {
    checkTurn();
    final bounding = _validate(wall);
    if (bounding.error case final String error) throw GameRule(error);
    _applyCapture((
      wall: wall,
      captured: bounding.captured,
    ), grantBonus: grantBonus);
  }

  void _applyCapture(_ValidatedWall capture, {required bool grantBonus}) {
    final wall = capture.wall;
    final before = scores2[active];
    var taken = 0;
    for (var id = 0; id < colors.length; id++) {
      if (colors[id] != 0 &&
          colors[id] != turnColor &&
          strictlyInside(x(id) * 4, y(id) * 4, wall)) {
        colors[id] = turnColor;
        taken++;
      }
    }
    for (final index in capture.captured.reversed) {
      territories.removeAt(index);
    }
    territories.add(Territory(active, wall, _area2(wall)));
    final gained = scores2[active] - before;
    record(
      'Захват',
      gained >= 6 || taken >= 2 ? 'Замечательный ход' : 'Хороший ход',
      gained,
      placed,
      taken: taken,
    );
    // A capture during the bonus still counts, but cannot start another bonus.
    complete(extra: grantBonus && !bonusTurn);
  }

  int _area2(List<int> wall) {
    var area2 = 0;
    for (var i = 0; i < wall.length; i++) {
      final a = wall[i], b = wall[(i + 1) % wall.length];
      area2 += x(a) * y(b) - x(b) * y(a);
    }
    return area2.abs();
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
  }) {
    moves.add({
      'player': active,
      'action': action,
      'quality': quality,
      'gained2': gained2,
      'vertex': vertex,
      'taken': taken,
      'evaluation': evaluation,
      'scores2': scores2,
    });
  }

  void complete({required bool extra}) {
    path.clear();
    placed = null;
    bonusTurn = extra;
    if (!Iterable<int>.generate(colors.length).any(available)) {
      finished = true;
      bonusTurn = false;
      finishReason = 'Нет свободных пересечений';
    } else if (!extra) {
      active = (active + 1) % players.length;
    }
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
  }

  // Removing the new point reduces cycle search to paths between pairs of
  // its neighbors. BFS finds long, sparse contours without a depth limit.
  List<int>? findNewCycle(int start) => _findNewCycle(start)?.wall;

  _ValidatedWall? _findNewCycle(int start) {
    final links = <int, List<int>>{};
    List<int> edges(int id) => links.putIfAbsent(
      id,
      () => neighbors(id)
          .where((next) => colors[next] == turnColor && edgeFree(id, next))
          .toList(),
    );
    final around = edges(start);
    if (around.length < 2) return null;
    _ValidatedWall? best;
    var bestGain = 0;
    final parents = List<int>.filled(colors.length, -1);
    final queue = <int>[];
    bool diagonal(int a, int b) => x(a) != x(b) && y(a) != y(b);
    for (final diagonalAllowed in [false, true]) {
      final eligible = diagonalAllowed
          ? around
          : around.where((point) => !diagonal(start, point)).toList();
      for (var i = 0; i + 1 < eligible.length; i++) {
        final first = eligible[i];
        for (final last in eligible.skip(i + 1)) {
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
          final result = _validate(wall);
          if (result.error != null) continue;
          final gain =
              _area2(wall) -
              result.captured
                  .map((index) => territories[index])
                  .where((territory) => territory.player == active)
                  .fold<int>(0, (area, territory) => area + territory.area2);
          if (gain > bestGain) {
            best = (wall: wall, captured: result.captured);
            bestGain = gain;
          }
        }
      }
    }
    return best;
  }

  _ValidatedWall? _findBotCycle(
    int start,
    int limit,
    bool Function(int, int) canUseEdge, {
    int budget = 500,
  }) {
    final wall = [start];
    final used = {start};
    final old = territories.map((t) => t.wall).toList();
    bool crossesWall(int a, int b) => Iterable<int>.generate(
      wall.length - 1,
    ).any((i) => crosses(a, b, wall[i], wall[i + 1]));
    _ValidatedWall? search(int at) {
      if (--budget < 0) return null;
      if (wall.length >= 3 &&
          adjacent(at, start) &&
          canUseEdge(at, start) &&
          !crossesWall(at, start)) {
        final result = validateBoundary(size, colors, old, wall);
        if (result.error == null) {
          return (wall: List.of(wall), captured: result.captured);
        }
      }
      if (wall.length >= limit) return null;
      for (final next in neighbors(at)) {
        if (colors[next] != turnColor ||
            used.contains(next) ||
            !canUseEdge(at, next))
          continue;
        if (crossesWall(at, next)) continue;
        wall.add(next);
        used.add(next);
        final result = search(next);
        if (result != null) return result;
        used.remove(next);
        wall.removeLast();
      }
      return null;
    }

    return search(start);
  }

  void playBot(int level, Random random, {required int player}) {
    checkTurn();
    if (active != player || placed != null || path.isNotEmpty) {
      throw const GameRule('Сейчас не ход бота');
    }
    final choices = Iterable<int>.generate(
      colors.length,
    ).where(available).toList()..shuffle(random);
    if (choices.isEmpty) {
      complete(extra: false);
      return;
    }
    final edgeAvailability = <int, bool>{};
    bool canUseEdge(int a, int b) {
      if (territories.isEmpty) return true;
      final key = min<int>(a, b) * colors.length + max<int>(a, b);
      return edgeAvailability.putIfAbsent(key, () => edgeFree(a, b));
    }

    if (level > 0) {
      double value(int p) =>
          neighbors(p).fold(
            0.0,
            (v, q) =>
                v + (colors[q] == turnColor ? 4 : (colors[q] != 0 ? 1.4 : 0.0)),
          ) -
          ((x(p) - size / 2).abs() + (y(p) - size / 2).abs()) * .18;
      final values = {for (final p in choices) p: value(p)};
      choices.sort((a, b) => values[b]!.compareTo(values[a]!));
    }
    if (level > 0) {
      for (final p in choices.take(level == 1 ? 4 : 12)) {
        _ValidatedWall? wall;
        colors[p] = turnColor;
        try {
          wall = _findBotCycle(p, level == 1 ? 5 : 9, canUseEdge);
        } finally {
          colors[p] = 0;
        }
        if (wall != null) {
          tap(p);
          _applyCapture(wall, grantBonus: false);
          return;
        }
      }
    }
    tap(choices.first);
    if (level == 0 && random.nextInt(3) == 0) {
      final wall = _findBotCycle(choices.first, 4, canUseEdge, budget: 50);
      if (wall != null) {
        _applyCapture(wall, grantBonus: false);
        return;
      }
    }
    pass(automatic: false, grantBonus: false);
  }
}

String formatArea(int area2) =>
    area2.isEven ? '${area2 ~/ 2}' : '${area2 ~/ 2},5';
