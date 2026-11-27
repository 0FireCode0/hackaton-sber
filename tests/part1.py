"""Black-box tests for the part 1 executable; standard library only."""

import argparse
from collections import Counter
from dataclasses import dataclass
from itertools import combinations
from pathlib import Path
from random import Random
import subprocess


def segments(polygon):
    return zip(polygon, polygon[1:] + polygon[:1])


def cross(a, b, p):
    return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])


def self_intersects(polygon):
    if len(set(polygon)) < len(polygon):
        return True
    return any(
        cross(a, b, c) * cross(a, b, d) < 0 and cross(c, d, a) * cross(c, d, b) < 0
        for (a, b), (c, d) in combinations(segments(polygon), 2)
    )


def wall(polygon):
    return frozenset(tuple(sorted(edge)) for edge in segments(polygon))


def strictly_inside(point, polygon):
    """Horizontal ray parity; point is scaled by four, polygon is not."""
    px, py = point
    inside = False
    for (x, y), (u, v) in segments(polygon):
        dx, dy = u - x, v - y
        ax, ay = 4 * x, 4 * y
        bx, by = 4 * u, 4 * v
        side = dx * (py - ay) - dy * (px - ax)
        if side == 0 and min(ax, bx) <= px <= max(ax, bx) and min(ay, by) <= py <= max(ay, by):
            return False
        if (ay > py) != (by > py) and (side > 0) == (dy > 0):
            inside = not inside
    return inside


def open_edge_samples(polygon):
    # Unit edges meet only at endpoints or at the midpoint of a diagonal.
    # Sample the open intervals on either side of any possible crossing.
    for (x, y), (u, v) in segments(polygon):
        for t in ((1, 3) if x != u and y != v else (2,)):
            yield 4 * x + t * (u - x), 4 * y + t * (v - y)


def scanlines(polygon, n):
    # Sort the x crossings of each horizontal ray. Boundary events only
    # occur at integer or half-integer y, so one ray per open band suffices.
    rows = [[] for _ in range(2 * n)]
    for (x, y), (u, v) in segments(polygon):
        if y == v:
            continue
        lo = min(y, v)
        for band, sample in enumerate((4 * lo + 1, 4 * lo + 3), 2 * lo):
            rows[band].append(4 * x + (sample - 4 * y) * (u - x) // (v - y))
    for row in rows:
        row.sort()
    return [list(zip(row[::2], row[1::2])) for row in rows]


def reference(case):
    polygon = case.new
    if any(max(abs(x - u), abs(y - v)) != 1 for (x, y), (u, v) in segments(polygon)):
        return "Not neighbors\n"
    colors = {case.rows[y][x] for x, y in polygon}
    if "." in colors:
        return "No point\n"
    if len(colors) != 1:
        return "Different colors\n"
    if self_intersects(polygon):
        return "Self-intersection\n"
    boundary = wall(polygon)
    if any(boundary == wall(old) for old in case.old):
        return "Duplicate\n"
    if any(strictly_inside(p, old) for p in open_edge_samples(polygon) for old in case.old):
        return "Inside\n"

    n = len(case.rows) - 1
    outer = scanlines(polygon, n)
    captured = []
    for i, old in enumerate(case.old, 1):
        inner = scanlines(old, n)
        if all(any(a <= x <= y <= b for a, b in cover)
               for cover, covered in zip(outer, inner) for x, y in covered):
            captured.append(str(i))
    return "OK\n" + " ".join(captured) + "\n"


@dataclass
class Case:
    name: str
    rows: list
    old: list
    new: list

    def stdin(self):
        polygons = [" ".join(map(str, [len(p), *(v for point in p for v in point)]))
                    for p in [*self.old, self.new]]
        return "\n".join([str(len(self.rows) - 1), *self.rows, str(len(self.old)), *polygons]) + "\n"


def case(name, n, old, new, paint=None):
    rows = [["."] * (n + 1) for _ in range(n + 1)]
    for polygon in [*old, new]:
        for x, y in polygon:
            rows[y][x] = "R"
    for (x, y), color in (paint or {}).items():
        rows[y][x] = color
    return Case(name, ["".join(row) for row in rows], old, new)


def outline(*corners):
    polygon = []
    for (x, y), (u, v) in segments(corners):
        length = max(abs(u - x), abs(v - y))
        polygon.extend((x + i * (u - x) // length, y + i * (v - y) // length) for i in range(length))
    return polygon


def rectangle(x, y, u, v):
    return outline((x, y), (u, y), (u, v), (x, v))


def triangle(x, y):
    return [(x, y), (x + 1, y + 1), (x, y + 1)]


def fixtures():
    square = rectangle(0, 0, 1, 1)
    first = triangle(0, 0)
    second = [(1, 0), (0, 1), (1, 1)]
    black = triangle(1, 1)
    concave = outline((0, 0), (6, 0), (6, 6), (4, 6), (4, 2), (2, 2), (2, 6), (0, 6))
    tiles = [rectangle(x, y, x + 1, y + 1) for y in range(20) for x in range(20)]
    return [
        (case("minimum-board", 1, [], first), "OK\n\n"),
        (case("closing-edge-priority", 3, [], [(0, 0), (1, 0), (2, 1)], {(0, 0): ".", (2, 1): "B"}), "Not neighbors\n"),
        (case("missing-before-mixed-and-crossing", 1, [], [(0, 0), (1, 1), (1, 0), (0, 1)], {(1, 1): "B", (0, 1): "."}), "No point\n"),
        (case("mixed-before-repeat", 2, [], [(0, 0), (1, 1), (0, 1), (1, 1)], {(0, 1): "B"}), "Different colors\n"),
        (case("crossing-diagonals", 2, [], [(0, 0), (1, 1), (1, 0), (0, 1)]), "Self-intersection\n"),
        (case("reversed-rotated-duplicate", 3, [square], square[1::-1] + square[:1:-1]), "Duplicate\n"),
        (case("duplicate-of-second-territory", 2, [first, rectangle(1, 0, 2, 1)], rectangle(1, 0, 2, 1)[::-1]), "Duplicate\n"),
        (case("diagonal-chord", 1, [square], first), "Inside\n"),
        (case("half-diagonal-inside", 1, [first], second), "Inside\n"),
        (case("strictly-inside-without-contact", 4, [rectangle(0, 0, 4, 4)], black), "Inside\n"),
        (case("adjacent-shared-wall", 2, [square], rectangle(1, 0, 2, 1)), "OK\n\n"),
        (case("touches-at-a-corner", 2, [square], triangle(1, 1)), "OK\n\n"),
        (case("captures-with-shared-wall", 1, [first], square), "OK\n1\n"),
        (case("captures-opposite-color", 3, [black], rectangle(0, 0, 3, 3), dict.fromkeys(black, "B")), "OK\n1\n"),
        (case("concave-notch-and-nonconsecutive-ids", 6, [triangle(0, 1), rectangle(2, 3, 4, 5), triangle(4, 4), triangle(5, 5)], concave), "OK\n1 3 4\n"),
        (case("maximum-board-with-400-territories", 20, tiles, rectangle(0, 0, 20, 20)[::-1]),
         "OK\n" + " ".join(map(str, range(1, 401))) + "\n"),
    ]


def random_polygon(rng, n):
    x, y = rng.randrange(n - 1), rng.randrange(n - 1)
    u, v = min(n, x + rng.randint(2, 3)), min(n, y + rng.randint(2, 3))
    directions = [(dx, dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]
    for _ in range(30):
        polygon = [(rng.randint(x, u), rng.randint(y, v))]
        for _ in range(rng.randint(2, 11)):
            a, b = polygon[-1]
            moves = [(a + dx, b + dy) for dx, dy in directions
                     if x <= a + dx <= u and y <= b + dy <= v and (a + dx, b + dy) not in polygon]
            if not moves:
                break
            polygon.append(rng.choice(moves))
        a, b = polygon[0]
        c, d = polygon[-1]
        if len(polygon) >= 3 and max(abs(a - c), abs(b - d)) == 1 and not self_intersects(polygon):
            return polygon
    return triangle(x, y)


def random_case(rng, target, number):
    n = rng.randint(4, 10)
    old = []
    for _ in range(rng.randint(3, 9)):
        poly = random_polygon(rng, n)
        if all(wall(poly) != wall(other)
               and not any(strictly_inside(p, other) for p in open_edge_samples(poly))
               and not any(strictly_inside(p, poly) for p in open_edge_samples(other)) for other in old):
            old.append(poly)
    paint = {}
    new = random_polygon(rng, n)
    if target == "Duplicate":
        new = rng.choice(old)[::-1]
        offset = rng.randrange(len(new))
        new = new[offset:] + new[:offset]
    elif target in ("No point", "Different colors"):
        free = sorted(set(new) - {p for poly in old for p in poly})
        if free:
            paint[rng.choice(free)] = "." if target == "No point" else "B"
    elif target in ("Not neighbors", "Self-intersection"):
        i = rng.randrange(len(new))
        extra = [new[i]] if target == "Not neighbors" else [new[i], new[i - 1]]
        new = new[:i] + extra + new[i:]
    elif target in ("OK (one)", "OK (multiple)"):
        new = rectangle(rng.randrange(n // 2), rng.randrange(n // 2), rng.randint(n // 2 + 1, n), rng.randint(n // 2 + 1, n))
    return case(f"generated-{number:03d}", n, old, new, paint)


def category(answer):
    first, *rest = answer.splitlines()
    if first != "OK":
        return first
    count = len(rest[0].split())
    return "OK (none)" if count == 0 else "OK (one)" if count == 1 else "OK (multiple)"


def suite():
    cases = fixtures()
    counts = Counter()
    seen = set()
    for test, expected in cases:
        actual = reference(test)
        if actual != expected:
            raise RuntimeError(f"Reference failed hand-checked case {test.name}: {actual!r} != {expected!r}")
        counts[category(expected)] += 1
        seen.add(test.stdin())
    rng = Random(64192)
    targets = {name: 10 for name in counts}
    targets["OK (none)"] = 20
    for target, total in targets.items():
        for _ in range(400):
            if counts[target] == total:
                break
            test = random_case(rng, target, len(cases) + 1)
            data = test.stdin()
            if data in seen:
                continue
            expected = reference(test)
            if category(expected) == target:
                cases.append((test, expected))
                seen.add(data)
                counts[target] += 1
        if counts[target] != total:
            raise RuntimeError(f"Could not generate {total} cases for {target}")
    if len(cases) != 100 or len(seen) != len(cases):
        raise RuntimeError("Expected 100 distinct inputs")
    return cases


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path, nargs="?", help="compiled C++17 solution")
    parser.add_argument("--export", type=Path, help="create a directory with numbered .in/.out test pairs")
    args = parser.parse_args()
    if not (args.binary or args.export):
        parser.error("provide a binary, --export, or both")
    cases = suite()
    if args.export:
        args.export.mkdir(parents=True)
    counts = Counter()
    for number, (test, expected) in enumerate(cases, 1):
        data = test.stdin()
        if args.export:
            (args.export / f"{number:03d}.in").write_text(data, encoding="ascii")
            (args.export / f"{number:03d}.out").write_text(expected, encoding="ascii")
        if args.binary:
            result = subprocess.run([args.binary.resolve()], input=data, text=True, capture_output=True, timeout=3)
            if result.returncode != 0 or result.stdout != expected:
                raise SystemExit(f"#{number} {test.name}, exit {result.returncode}\n"
                                 f"input:\n{data}expected: {expected!r}\n"
                                 f"actual: {result.stdout!r}\nstderr: {result.stderr}")
        counts[category(expected)] += 1
    print(f"{len(cases)}/{len(cases)} {'passed' if args.binary else 'exported'}")
    for name, count in sorted(counts.items()):
        print(f"{name}: {count}")


if __name__ == "__main__":
    main()
