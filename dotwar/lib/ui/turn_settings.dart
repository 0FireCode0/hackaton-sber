import 'package:dotwar_core/game.dart';
import 'package:flutter/material.dart';

String turnTimeLabel(int seconds) =>
    seconds == 0 ? 'Без ограничения' : '$seconds сек.';

class TurnTimeField extends StatelessWidget {
  const TurnTimeField(this.seconds, this.onChanged, {super.key});
  final int seconds;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    isExpanded: true,
    initialValue: seconds,
    decoration: const InputDecoration(
      labelText: 'Время на ход',
      prefixIcon: Icon(Icons.timer_outlined),
    ),
    items: [
      for (final value in [
        0,
        Game.minTurnSeconds,
        10,
        15,
        20,
        30,
        45,
        60,
        90,
        Game.maxTurnSeconds,
      ])
        DropdownMenuItem(value: value, child: Text(turnTimeLabel(value))),
    ],
    onChanged: onChanged == null ? null : (value) => onChanged!(value!),
  );
}

class BotDifficultyField extends StatelessWidget {
  const BotDifficultyField(this.label, this.level, this.onChanged, {super.key});
  final String label;
  final int level;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    isExpanded: true,
    initialValue: level,
    decoration: InputDecoration(labelText: label),
    items: const [
      DropdownMenuItem(value: 0, child: Text('Лёгкий')),
      DropdownMenuItem(value: 1, child: Text('Средний')),
      DropdownMenuItem(value: 2, child: Text('Сложный')),
    ],
    onChanged: (value) => onChanged(value!),
  );
}

class DemoSpeedField extends StatelessWidget {
  const DemoSpeedField(this.delay, this.onChanged, {super.key});

  static const defaultDelay = 1000;
  final int delay;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    isExpanded: true,
    initialValue: delay,
    decoration: const InputDecoration(
      labelText: 'Скорость показа',
      prefixIcon: Icon(Icons.speed_rounded),
    ),
    items: const [
      DropdownMenuItem(value: 2000, child: Text('Медленно · 2 сек.')),
      DropdownMenuItem(value: defaultDelay, child: Text('Обычно · 1 сек.')),
      DropdownMenuItem(value: 400, child: Text('Быстро · 0,4 сек.')),
      DropdownMenuItem(value: 150, child: Text('Очень быстро · 0,15 сек.')),
    ],
    onChanged: (value) => onChanged(value!),
  );
}
