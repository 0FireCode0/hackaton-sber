import 'package:dotwar_core/game.dart';
import 'package:flutter/material.dart';

class TurnTimeField extends StatelessWidget {
  const TurnTimeField(this.seconds, this.onChanged, {super.key});
  final int seconds;
  final ValueChanged<int> onChanged;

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
        DropdownMenuItem(
          value: value,
          child: Text(value == 0 ? 'Без ограничения' : '$value сек.'),
        ),
    ],
    onChanged: (value) => onChanged(value!),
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
