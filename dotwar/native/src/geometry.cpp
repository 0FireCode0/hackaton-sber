#define DOTWAR_GEOMETRY_LIBRARY
#include "../../../main.cpp"
#include <cstring>

#ifdef _WIN32
#define DOTWAR_EXPORT __declspec(dllexport)
#else
#define DOTWAR_EXPORT __attribute__((visibility("default")))
#endif

// Layout: board width; (N+1)^2 colors; K; K length/vertex arrays; new length/vertices.
// Vertices are zero-based row-major indices. A negative return value is an error;
// otherwise the result is the number of captured zero-based territory indices.
extern "C" DOTWAR_EXPORT int32_t dotwar_validate(const int32_t* input, int32_t* result) {
    const int n = *input++;
    if (n < 1 || n > kMaxN) return -7;
    const int stride = n + 1;
    const Mask width = (Mask{1} << n) - 1;
    Board board{};
    for (int y = 0; y <= n; ++y) {
        for (int x = 0; x <= n; ++x) {
            const int color = *input++;
            if (color < 0 || color > 3) return -7;
            board[y][x] = static_cast<unsigned char>(1u << color);
        }
    }
    const auto next_point = [&] {
        const int cell = *input++;
        return Point{cell % stride, cell / stride};
    };
    const int count = *input++;
    if (count < 0) return -7;
    std::vector<Territory> territories;
    std::vector<FaceRow> faces;
    territories.reserve(count);
    faces.reserve(count);
    for (int i = 0; i < count; ++i) {
        const int size = *input++;
        if (size < 3) return -7;
        Boundary walls;
        const auto first = next_point();
        auto previous = first;
        for (int j = 1; j < size; ++j) {
            const auto current = next_point();
            walls.add_edge(previous, current);
            previous = current;
        }
        walls.add_edge(previous, first);
        territories.push_back({faces.size(), walls.first_row, walls.end_row});
        for (int y = walls.first_row; y < walls.end_row; ++y) {
            faces.push_back(interior_faces(walls.rows[y], width));
        }
    }
    const int size = *input++;
    if (size < 3) return -7;
    Boundary proposed;
    std::vector<std::size_t> captured;
    const char* error = check_proposed(size, next_point, board, proposed);
    if (!error) error = check_regions(proposed, width, territories, faces, captured);
    if (error) {
        const char* errors[] = {"Not neighbors", "No point", "Different colors",
                                "Self-intersection", "Duplicate", "Inside"};
        for (int i = 0; i < 6; ++i) {
            if (std::strcmp(errors[i], error) == 0) return -1 - i;
        }
        return -7;
    }
    for (std::size_t i = 0; i < captured.size(); ++i) {
        result[i] = static_cast<int32_t>(captured[i] - 1);
    }
    return static_cast<int32_t>(captured.size());
}
