#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <vector>

#ifdef _WIN32
#include <io.h>
#else
#include <unistd.h>
#endif

namespace {

constexpr int kMaxN = 20;
constexpr unsigned char kEmpty = 1;
constexpr unsigned char kRed = 2;
constexpr unsigned char kBlack = 4;
using Mask = std::uint32_t;

struct Point {
    int x;
    int y;
};

bool stdin_is_terminal() {
#ifdef _WIN32
    return ::_isatty(::_fileno(stdin)) != 0;
#else
    return ::isatty(::fileno(stdin)) != 0;
#endif
}

class Input {
public:
    char symbol() {
        char c = next_char();
        while (c != '\0' && c <= ' ') {
            c = next_char();
        }
        return c;
    }

    std::size_t number() {
        std::size_t value = 0;
        for (char c = symbol(); c >= '0' && c <= '9'; c = next_char()) {
            value = value * 10 + (c - '0');
        }
        return value;
    }

    Point point() {
        return {static_cast<int>(number()), static_cast<int>(number())};
    }

private:
    char next_char() {
        if (cursor_ == size_) {
            // A terminal must respond to the last input line before EOF.
            // Block reads are useful when a file or the judge supplies stdin.
            if (interactive_) {
                const int c = std::getchar();
                return c == EOF ? '\0' : static_cast<char>(c);
            }
            size_ = std::fread(buffer_, 1, sizeof(buffer_), stdin);
            cursor_ = 0;
            if (size_ == 0) {
                return '\0';
            }
        }
        return buffer_[cursor_++];
    }

    char buffer_[1 << 16];
    std::size_t cursor_ = 0;
    std::size_t size_ = 0;
    const bool interactive_ = stdin_is_terminal();
};

bool are_neighbors(Point a, Point b) {
    const int dx = a.x - b.x;
    const int dy = a.y - b.y;
    return dx >= -1 && dx <= 1 && dy >= -1 && dy <= 1 &&
           (dx != 0 || dy != 0);
}

struct WallRow {
    Mask horizontal = 0;  // Between (x, y) and (x + 1, y).
    Mask vertical = 0;    // Between (x, y) and (x, y + 1).
    Mask backslash = 0;   // From the top left corner of cell (x, y).
    Mask slash = 0;       // From the bottom left corner of cell (x, y).
};

struct Boundary {
    std::array<WallRow, kMaxN + 1> rows{};
    int first_row = kMaxN;
    int end_row = 0;  // Exclusive for cell rows.

    // Given neighboring points, a proper edge crossing can only occur
    // between the two diagonals of the same cell.
    bool add_edge(Point a, Point b) {
        const int x = std::min(a.x, b.x);
        const int y = std::min(a.y, b.y);
        first_row = std::min(first_row, y);
        end_row = std::max(end_row, std::max(a.y, b.y));

        const Mask bit = Mask{1} << x;
        auto& row = rows[y];
        if (a.y == b.y) {
            row.horizontal |= bit;
        } else if (a.x == b.x) {
            row.vertical |= bit;
        } else if ((a.x < b.x) == (a.y < b.y)) {
            row.backslash |= bit;
            return (row.slash & bit) == 0;
        } else {
            row.slash |= bit;
            return (row.backslash & bit) == 0;
        }
        return true;
    }
};

// The two diagonals divide a cell into four open triangles.
// Each mask stores the interior triangles of one type in an entire row.
struct FaceRow {
    Mask left;
    Mask right;
    Mask top;
    Mask bottom;

    bool is_subset_of(const FaceRow& other) const {
        return ((left & ~other.left) | (right & ~other.right) |
                (top & ~other.top) | (bottom & ~other.bottom)) == 0;
    }

    bool operator==(const FaceRow& other) const {
        return left == other.left && right == other.right &&
               top == other.top && bottom == other.bottom;
    }
};

FaceRow interior_faces(const WallRow& walls, Mask board_width) {
    const Mask diagonals = walls.backslash ^ walls.slash;

    // Scan left to right. At the left triangle of column x, the ray has
    // crossed vertical walls through column x and diagonals before column x.
    // Prefix XOR calculates all the crossing parities in five shifts.
    Mask left = walls.vertical ^ (diagonals << 1);
    left ^= left << 1;
    left ^= left << 2;
    left ^= left << 4;
    left ^= left << 8;
    left ^= left << 16;
    left &= board_width;

    return {left, left ^ diagonals, left ^ walls.backslash, left ^ walls.slash};
}

struct Territory {
    std::size_t offset;
    int first_row;
    int end_row;
};

using Interior = std::array<FaceRow, kMaxN>;

bool boundary_enters_interior(const Boundary& proposed, const Territory& old,
                              const FaceRow* faces) {
    const int start = std::max(proposed.first_row, old.first_row);
    const int end = std::min(proposed.end_row, old.end_row);
    for (int y = start; y < end; ++y) {
        const auto& walls = proposed.rows[y];
        const auto& row = faces[y - old.first_row];

        // The open part of a wall segment is strictly inside exactly when
        // both triangles touching it are inside the same old territory.
        // Check each diagonal in two halves to catch crossings at cell centers.
        const Mask vertical = walls.vertical & row.left & (row.right << 1);
        const Mask backslash = walls.backslash &
                               ((row.left & row.top) | (row.right & row.bottom));
        const Mask slash = walls.slash &
                           ((row.right & row.top) | (row.left & row.bottom));
        if ((vertical | backslash | slash) != 0) {
            return true;
        }
    }

    // Horizontal walls may lie on either outermost row of the new boundary.
    const int first_line = std::max(proposed.first_row, old.first_row + 1);
    const int last_line = std::min(proposed.end_row, old.end_row - 1);
    for (int y = first_line; y <= last_line; ++y) {
        const auto offset = y - old.first_row;
        if ((proposed.rows[y].horizontal & faces[offset - 1].bottom &
             faces[offset].top) != 0) {
            return true;
        }
    }
    return false;
}

using Board = std::array<std::array<unsigned char, kMaxN + 1>, kMaxN + 1>;

template <class NextPoint>
const char* check_proposed(std::size_t count, NextPoint next_point,
                           const Board& board, Boundary& walls) {
    const Point first = next_point();
    Point previous = first;
    std::array<Mask, kMaxN + 1> seen{};
    unsigned colors = 0;
    bool self_intersection = false;

    const auto visit = [&](Point p) {
        colors |= board[p.y][p.x];
        const Mask bit = Mask{1} << p.x;
        self_intersection |= (seen[p.y] & bit) != 0;
        seen[p.y] |= bit;
    };

    visit(first);
    for (std::size_t i = 1; i < count; ++i) {
        const Point current = next_point();
        if (!are_neighbors(previous, current)) {
            return "Not neighbors";
        }
        self_intersection |= !walls.add_edge(previous, current);
        visit(current);
        previous = current;
    }
    if (!are_neighbors(previous, first)) {
        return "Not neighbors";
    }
    self_intersection |= !walls.add_edge(previous, first);

    if ((colors & kEmpty) != 0) {
        return "No point";
    }
    if ((colors & (colors - 1)) != 0) {
        return "Different colors";
    }
    return self_intersection ? "Self-intersection" : nullptr;
}

const char* check_regions(const Boundary& proposed, Mask width,
                          const std::vector<Territory>& territories,
                          const std::vector<FaceRow>& existing_faces,
                          std::vector<std::size_t>& captured) {
    Interior interior{};
    for (int y = proposed.first_row; y < proposed.end_row; ++y) {
        interior[y] = interior_faces(proposed.rows[y], width);
    }

    bool inside = false;
    for (std::size_t index = 0; index < territories.size(); ++index) {
        const auto& old = territories[index];
        const FaceRow* faces = existing_faces.data() + old.offset;
        const auto height = old.end_row - old.first_row;
        const auto new_rows = interior.begin() + old.first_row;
        const bool same_span = old.first_row == proposed.first_row &&
                               old.end_row == proposed.end_row;

        // Equal interiors identify the same wall regardless of start or direction.
        if (same_span && std::equal(faces, faces + height, new_rows)) {
            return "Duplicate";
        }
        if (inside) {
            continue;
        }
        if (old.first_row >= proposed.first_row && old.end_row <= proposed.end_row &&
            std::equal(faces, faces + height, new_rows,
                       [](const FaceRow& old_row, const FaceRow& new_row) {
                           return old_row.is_subset_of(new_row);
                       })) {
            captured.push_back(index + 1);
        } else {
            inside = boundary_enters_interior(proposed, old, faces);
        }
    }
    return inside ? "Inside" : nullptr;
}

}  // namespace

#ifndef DOTWAR_GEOMETRY_LIBRARY
int main(int argc, char* argv[]) {
    if (argc > 1 && std::freopen(argv[1], "r", stdin) == nullptr) {
        std::perror(argv[1]);
        return 1;
    }

    Input input;
    const int n = static_cast<int>(input.number());
    if (n == 0) {
        return 0;
    }
    const Mask board_width = (Mask{1} << n) - 1;

    Board board{};
    for (int y = 0; y <= n; ++y) {
        for (int x = 0; x <= n; ++x) {
            const char color = input.symbol();
            board[y][x] = color == '.' ? kEmpty : (color == 'R' ? kRed : kBlack);
        }
    }

    const auto territory_count = input.number();
    std::vector<Territory> territories;
    std::vector<FaceRow> existing_faces;
    territories.reserve(territory_count);
    existing_faces.reserve(territory_count);
    for (std::size_t index = 0; index < territory_count; ++index) {
        Boundary walls;
        const auto count = input.number();
        const Point first = input.point();
        Point previous = first;
        for (std::size_t i = 1; i < count; ++i) {
            const Point current = input.point();
            walls.add_edge(previous, current);
            previous = current;
        }
        walls.add_edge(previous, first);

        territories.push_back({existing_faces.size(), walls.first_row, walls.end_row});
        for (int y = walls.first_row; y < walls.end_row; ++y) {
            existing_faces.push_back(interior_faces(walls.rows[y], board_width));
        }
    }

    Boundary proposed;
    const auto count = input.number();
    if (const char* error = check_proposed(count, [&] { return input.point(); }, board, proposed)) {
        std::puts(error);
        return 0;
    }

    std::vector<std::size_t> captured;
    if (const char* error = check_regions(proposed, board_width, territories, existing_faces, captured)) {
        std::puts(error);
        return 0;
    }
    std::puts("OK");
    for (std::size_t i = 0; i < captured.size(); ++i) {
        std::printf("%s%zu", i == 0 ? "" : " ", captured[i]);
    }
    std::putchar('\n');
}
#endif
