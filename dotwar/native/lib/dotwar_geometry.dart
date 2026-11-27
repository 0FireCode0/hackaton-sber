import 'dart:ffi';

import 'package:ffi/ffi.dart';

@Native<Int32 Function(Pointer<Int32>, Pointer<Int32>)>(
  symbol: 'dotwar_validate',
)
external int _validate(Pointer<Int32> input, Pointer<Int32> captures);

const geometryErrors = <String>[
  '',
  'Точки должны быть соседними',
  'На этом месте нет точки',
  'Стена должна проходить через точки одного цвета',
  'Стена пересекает себя',
  'Такая стена уже построена',
  'Стена проходит внутри захваченной территории',
  'Для стены нужны хотя бы три точки',
];

({String? error, List<int> captured}) validateBoundary(
  int size,
  List<int> colors,
  List<List<int>> walls,
  List<int> proposed,
) {
  final vertices = (size + 1) * (size + 1);
  if (size < 1 ||
      size > 20 ||
      colors.length != vertices ||
      proposed.any((p) => p < 0 || p >= vertices) ||
      walls.any(
        (wall) => wall.length < 3 || wall.any((p) => p < 0 || p >= vertices),
      )) {
    return (error: geometryErrors.last, captured: const <int>[]);
  }
  final length =
      3 +
      colors.length +
      walls.fold<int>(0, (sum, wall) => sum + 1 + wall.length) +
      proposed.length;
  final input = calloc<Int32>(length);
  final output = calloc<Int32>(walls.length + 1);
  try {
    final data = input.asTypedList(length);
    var i = 0;
    data[i++] = size;
    data.setAll(i, colors);
    i += colors.length;
    data[i++] = walls.length;
    for (final wall in [...walls, proposed]) {
      data[i++] = wall.length;
      data.setAll(i, wall);
      i += wall.length;
    }
    final result = _validate(input, output);
    return result < 0
        ? (error: geometryErrors[-result], captured: const <int>[])
        : (error: null, captured: output.asTypedList(result).toList());
  } finally {
    calloc.free(input);
    calloc.free(output);
  }
}
