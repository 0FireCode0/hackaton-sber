#include <algorithm>
#include <array>
#include <bitset>
#include <cassert>
#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>

namespace {
constexpr int kMaxN = 20;
constexpr int kMaxPoints = (kMaxN + 1) * (kMaxN + 1);
constexpr int kMaxTriangles = 4 * kMaxN * kMaxN;
constexpr int kMaxEdges = 2 * kMaxN * (kMaxN + 1) + kMaxTriangles;

struct Point {
    int x, y;
};

using Polygon = std::vector<Point>;
using Region = std::bitset<kMaxTriangles>;
using EdgeMask = std::bitset<kMaxEdges>;

Polygon read_polygon() {
    int count;
    std::cin >> count;
    Polygon polygon(count);
    for (auto& [x, y] : polygon) {
        std::cin >> x >> y;
    }
    return polygon;
}

const char* boundary_error(const Polygon& polygon, const std::vector<std::string>& grid) {
    for (std::size_t i = 0; i < polygon.size(); ++i) {
        const auto [x, y] = polygon[i];
        const auto [next_x, next_y] = polygon[(i + 1) % polygon.size()];
        if (std::max(std::abs(x - next_x), std::abs(y - next_y)) != 1) {
            return "Not neighbors";
        }
    }

    const char color = grid[polygon.front().y][polygon.front().x];
    bool mixed = false;
    for (const auto [x, y] : polygon) {
        if (grid[y][x] == '.') {
            return "No point";
        }
        mixed |= grid[y][x] != color;
    }
    if (mixed) {
        return "Different colors";
    }

    std::bitset<kMaxPoints> points;
    std::bitset<kMaxN * kMaxN> diagonals;
    for (std::size_t i = 0; i < polygon.size(); ++i) {
        const auto [x, y] = polygon[i];
        const int vertex = y * (kMaxN + 1) + x;
        if (points[vertex]) {
            return "Self-intersection";
        }
        points.set(vertex);

        const auto [next_x, next_y] = polygon[(i + 1) % polygon.size()];
        if (x != next_x && y != next_y) {
            // Unit edges can only cross away from a vertex at a cell center.
            const int cell = std::min(y, next_y) * kMaxN + std::min(x, next_x);
            if (diagonals[cell]) {
                return "Self-intersection";
            }
            diagonals.set(cell);
        }
    }
    return nullptr;
}

// The two diagonals split each cell into four triangular faces. Every wall
// is a set of mesh edges, so a flood fill can classify faces exactly.
class Mesh {
public:
    struct Boundary {
        EdgeMask wall;
        int seed;
    };

    explicit Mesh(int n)
        : n_(n), axis_edges_(n * (n + 1)), faces_(4 * n * n),
          edges_(2 * axis_edges_ + faces_.size(), {-1, -1}) {
        for (int y = 0; y < n_; ++y) {
            for (int x = 0; x < n_; ++x) {
                const int first = 4 * (y * n_ + x);
                const int top_left = 2 * axis_edges_ + first;
                add_face(first, {horizontal(x, y), top_left, top_left + 1});
                add_face(first + 1, {vertical(x + 1, y), top_left + 1, top_left + 2});
                add_face(first + 2, {horizontal(x, y + 1), top_left + 2, top_left + 3});
                add_face(first + 3, {vertical(x, y), top_left + 3, top_left});
            }
        }
    }

    Boundary trace(const Polygon& polygon) const {
        Boundary result{};
        int twice_area = 0;
        int first_edge = -1;
        for (std::size_t i = 0; i < polygon.size(); ++i) {
            const Point a = polygon[i];
            const Point b = polygon[(i + 1) % polygon.size()];
            twice_area += a.x * b.y - b.x * a.y;

            int edge;
            if (a.y == b.y) {
                edge = horizontal(std::min(a.x, b.x), a.y);
            } else if (a.x == b.x) {
                edge = vertical(a.x, std::min(a.y, b.y));
            } else {
                const int x = std::min(a.x, b.x);
                const int y = std::min(a.y, b.y);
                const int corner = a.y == y ? (a.x == x ? 0 : 1) : (a.x == x ? 3 : 2);
                const int spoke = 2 * axis_edges_ + 4 * (y * n_ + x);
                edge = spoke + corner;
                result.wall.set(spoke + (corner + 2) % 4);
            }
            result.wall.set(edge);
            if (i == 0) {
                first_edge = edge;
            }
        }

        // The sign of the oriented area tells which side of the directed
        // first edge is inside. Use a face centroid scaled by six.
        const auto [left, right] = edges_[first_edge];
        const int cell = left / 4;
        constexpr int dx[] = {3, 5, 3, 1};
        constexpr int dy[] = {1, 3, 5, 3};
        const Point a = polygon[0];
        const Point b = polygon[1];
        const int x = 6 * (cell % n_ - a.x) + dx[left % 4];
        const int y = 6 * (cell / n_ - a.y) + dy[left % 4];
        const int cross = (b.x - a.x) * y - (b.y - a.y) * x;
        result.seed = (cross > 0) == (twice_area > 0) ? left : right;
        assert(result.seed >= 0);
        return result;
    }

    Region fill(const Boundary& boundary, EdgeMask* interior_edges = nullptr) const {
        Region region;
        std::array<int, kMaxTriangles> queue;
        int end = 0;
        queue[end++] = boundary.seed;
        region.set(boundary.seed);
        for (int head = 0; head < end; ++head) {
            const int face = queue[head];
            for (const int edge : faces_[face]) {
                if (boundary.wall[edge]) {
                    continue;
                }
                const auto [first, second] = edges_[edge];
                const int neighbor = first == face ? second : first;
                if (neighbor < 0) {
                    continue;
                }
                // Both incident faces are in this same region. Edges shared
                // by two distinct territories are not interior to either one.
                if (interior_edges != nullptr) {
                    interior_edges->set(edge);
                }
                if (!region[neighbor]) {
                    region.set(neighbor);
                    queue[end++] = neighbor;
                }
            }
        }
        return region;
    }

private:
    int horizontal(int x, int y) const { return y * n_ + x; }
    int vertical(int x, int y) const { return axis_edges_ + y * (n_ + 1) + x; }

    void add_face(int face, std::array<int, 3> edges) {
        faces_[face] = edges;
        for (const int edge : edges) {
            auto& incident = edges_[edge];
            incident[incident[0] < 0 ? 0 : 1] = face;
        }
    }

    int n_;
    int axis_edges_;
    std::vector<std::array<int, 3>> faces_;
    std::vector<std::array<int, 2>> edges_;
};
}  // namespace

int main() {
    std::ios::sync_with_stdio(false);
    std::cin.tie(nullptr);

    int n;
    if (!(std::cin >> n)) {
        return 0;
    }
    std::vector<std::string> grid(n + 1);
    for (auto& row : grid) {
        std::cin >> row;
    }

    const Mesh mesh(n);
    int count;
    std::cin >> count;
    std::vector<Region> existing;
    existing.reserve(count);
    EdgeMask interior_edges;
    for (int i = 0; i < count; ++i) {
        existing.push_back(mesh.fill(mesh.trace(read_polygon()), &interior_edges));
    }

    const Polygon polygon = read_polygon();
    if (const char* error = boundary_error(polygon, grid)) {
        std::cout << error << '\n';
        return 0;
    }
    const auto boundary = mesh.trace(polygon);
    const Region region = mesh.fill(boundary);
    if (std::find(existing.begin(), existing.end(), region) != existing.end()) {
        std::cout << "Duplicate\n";
        return 0;
    }
    if ((boundary.wall & interior_edges).any()) {
        std::cout << "Inside\n";
        return 0;
    }

    const Region outside = ~region;
    bool first = true;
    std::cout << "OK\n";
    for (int i = 0; i < count; ++i) {
        if ((existing[i] & outside).none()) {
            if (!first) {
                std::cout << ' ';
            }
            std::cout << i + 1;
            first = false;
        }
    }
    std::cout << '\n';
}
