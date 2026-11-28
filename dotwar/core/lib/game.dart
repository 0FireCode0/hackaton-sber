import 'dart:math';

import 'package:dotwar_geometry/dotwar_geometry.dart';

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

  Game(this.size, List<String> players, {this.active = 0, this.turnSeconds = 0})
    : players = List.unmodifiable(players),
      colors = List.filled((size + 1) * (size + 1), 0) {
    if (size < 4 || size > 20 || players.length < 2 || players.length > 3) {
      throw const GameRule('Выберите поле 4–20 и двух или трёх игроков');
    }
    if (!validTurnSeconds(turnSeconds)) {
      throw const GameRule('Выберите время хода от 5 до 120 секунд');
    }
    _startClock(DateTime.now());
  }

  static bool validTurnSeconds(int value) =>
      value == 0 || value >= minTurnSeconds && value <= maxTurnSeconds;

  factory Game.fromJson(Map<String, dynamic> json) {
    final game = Game(
      json['size'] as int,
      List<String>.from(json['players'] as List),
      active: json['active'] as int,
      turnSeconds: json['turnSeconds'] as int? ?? 0,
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
    if (turnSeconds > 0) 'turnSeconds': turnSeconds,
    if (turnDeadline != null) 'turnDeadline': turnDeadline,
  };

  void _startClock(DateTime now) {
    turnDeadline = finished || turnSeconds == 0
        ? null
        : now.millisecondsSinceEpoch + turnSeconds * 1000;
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

  List<int>? get closablePath =>
      path.length >= 3 &&
          adjacent(path.last, path.first) &&
          _validate(path).error == null
      ? List.of(path)
      : null;

  void pass({bool automatic = true, bool grantBonus = true}) {
    checkTurn();
    final p = placed;
    final wall =
        closablePath ?? (automatic && p != null ? findNewCycle(p) : null);
    if (wall != null) {
      capture(wall, grantBonus: grantBonus);
      return;
    }
    if (p == null) {
      if (bonusTurn) {
        record('Пропуск', 'Передача хода', 0, null);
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

  int _captureGain(List<int> wall, List<int> enclosed) =>
      _area2(wall) -
      enclosed.fold(0, (area, index) {
        final territory = territories[index];
        return area + (territory.player == active ? territory.area2 : 0);
      });

  void capture(List<int> wall, {bool grantBonus = true}) {
    checkTurn();
    final bounding = _validate(wall);
    if (bounding.error case final String error) throw GameRule(error);
    final before = scores2[active];
    final territory = Territory(active, wall, _area2(wall));
    final replacedWalls = [
      for (final index in bounding.captured) territories[index].wall.join(','),
    ];
    final taken = _claimTerritory(territory, bounding.captured);
    final gained = scores2[active] - before;
    record(
      'Захват',
      gained >= 6 || taken >= 2 ? 'Замечательный ход' : 'Хороший ход',
      gained,
      placed,
      taken: taken,
      territory: territory,
      replacedWalls: replacedWalls,
    );
    // A capture during the bonus still counts, but cannot start another bonus.
    complete(extra: grantBonus && !bonusTurn);
  }

  int _claimTerritory(Territory territory, List<int> replaced) {
    final color = territory.player + 1;
    var taken = 0;
    for (var id = 0; id < colors.length; id++) {
      if (colors[id] != 0 &&
          colors[id] != color &&
          strictlyInside(x(id) * 4, y(id) * 4, territory.wall)) {
        colors[id] = color;
        taken++;
      }
    }
    for (final index in replaced.reversed) {
      territories.removeAt(index);
    }
    territories.add(territory);
    return taken;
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
    Territory? territory,
    List<String> replacedWalls = const [],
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
      if (territory != null) 'territory': territory.toJson(),
      if (replacedWalls.isNotEmpty) 'replacedWalls': replacedWalls,
    });
  }

  bool get hasLegacyCaptures => moves.any(
    (move) => move['action'] == 'Захват' && move['territory'] == null,
  );

  Game replayAt(int turn) {
    RangeError.checkValueInInterval(turn, 0, moves.length, 'turn');
    if (turn == moves.length) return this;
    final position = Game(size, players, active: moves[turn]['player'] as int);
    final recordedWalls = {
      for (final move in moves)
        if (move['territory'] case {'wall': final List wall}) wall.join(','),
    };
    final knownWalls = territories
        .where((territory) => !recordedWalls.contains(territory.wall.join(',')))
        .toList();
    for (final move in moves.take(turn)) {
      final player = move['player'] as int;
      position.active = player;
      final vertex = move['vertex'] as int?;
      if (vertex != null) position.colors[vertex] = player + 1;
      if (move['territory'] case final Map<String, dynamic> saved) {
        final removed = Set<String>.from(
          move['replacedWalls'] as List? ?? const [],
        );
        position._claimTerritory(Territory.fromJson(saved), [
          for (final (index, territory) in position.territories.indexed)
            if (removed.contains(territory.wall.join(','))) index,
        ]);
      } else if (move['action'] == 'Захват') {
        position._replayLegacyCapture(move, knownWalls, vertex);
      }
      position.moves.add(move);
    }
    position.active = moves[turn]['player'] as int;
    return position;
  }

  void _replayLegacyCapture(
    Map<String, dynamic> move,
    List<Territory> knownWalls,
    int? vertex,
  ) {
    Territory? match;
    var replaced = <int>[];
    for (final territory in knownWalls) {
      if (territory.player != active ||
          (vertex != null && !territory.wall.contains(vertex)) ||
          territory.wall.any((id) => colors[id] != turnColor)) {
        continue;
      }
      final boundary = _validate(territory.wall);
      if (boundary.error != null ||
          _captureGain(territory.wall, boundary.captured) != move['gained2']) {
        continue;
      }
      final taken = Iterable<int>.generate(colors.length)
          .where(
            (id) =>
                colors[id] != 0 &&
                colors[id] != turnColor &&
                strictlyInside(x(id) * 4, y(id) * 4, territory.wall),
          )
          .length;
      if (taken != move['taken']) continue;
      // Older records only store the final walls. Skip ambiguous matches.
      if (match != null) return;
      match = territory;
      replaced = boundary.captured;
    }
    if (match != null) {
      _claimTerritory(match, replaced);
      knownWalls.remove(match);
    }
  }

  void complete({required bool extra, DateTime? now}) {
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
    _startClock(now ?? DateTime.now());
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

  // Removing the new point reduces cycle search to paths between pairs of
  // its neighbors. BFS finds long, sparse contours without a depth limit.
  List<int>? findNewCycle(int start) {
    final links = <int, List<int>>{};
    List<int> edges(int id) => links.putIfAbsent(
      id,
      () => neighbors(id)
          .where((next) => colors[next] == turnColor && edgeFree(id, next))
          .toList(),
    );
    final around = edges(start);
    if (around.length < 2) return null;
    List<int>? best;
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
          while (wall.last != first) {
            wall.add(parents[wall.last]);
          }
          wall.add(start);
          final result = _validate(wall);
          if (result.error != null) continue;
          final gain = _captureGain(wall, result.captured);
          if (gain > bestGain) {
            best = wall;
            bestGain = gain;
          }
        }
      }
    }
    return best;
  }

  List<int>? _findBotCycle(int start, int limit, {int budget = 500}) {
    final wall = [start];
    final used = {start};
    final old = territories.map((t) => t.wall).toList();
    List<int>? search(int at) {
      if (--budget < 0) return null;
      if (wall.length >= 3 &&
          adjacent(at, start) &&
          edgeFree(at, start) &&
          validateBoundary(size, colors, old, wall).error == null)
        return List.of(wall);
      if (wall.length >= limit) return null;
      for (final next in neighbors(at)) {
        if (colors[next] != turnColor ||
            used.contains(next) ||
            !edgeFree(at, next))
          continue;
        if (Iterable<int>.generate(
          wall.length - 1,
        ).any((i) => crosses(at, next, wall[i], wall[i + 1])))
          continue;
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

  void playBot(
    int level,
    Random random, {
    required int player,
    bool grantBonus = false,
  }) {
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
      List<int>? bestWall;
      int? bestPoint;
      var bestGain = 0;
      for (final p in choices.take(level == 1 ? 4 : 12)) {
        colors[p] = turnColor;
        try {
          final wall = level == 1 ? _findBotCycle(p, 5) : findNewCycle(p);
          if (wall == null) continue;
          final gain = _captureGain(wall, _validate(wall).captured);
          if (gain > bestGain) {
            bestGain = gain;
            bestPoint = p;
            bestWall = wall;
          }
          if (level == 1 && bestWall != null) break;
        } finally {
          colors[p] = 0;
        }
      }
      if (bestWall != null) {
        tap(bestPoint!);
        capture(bestWall, grantBonus: grantBonus);
        return;
      }
    }
    tap(choices.first);
    if (level == 0 && random.nextInt(3) == 0) {
      final wall = _findBotCycle(choices.first, 4, budget: 50);
      if (wall != null) {
        capture(wall, grantBonus: grantBonus);
        return;
      }
    }
    pass(automatic: false, grantBonus: false);
  }
}

String formatArea(int area2) =>
    area2.isEven ? '${area2 ~/ 2}' : '${area2 ~/ 2},5';
