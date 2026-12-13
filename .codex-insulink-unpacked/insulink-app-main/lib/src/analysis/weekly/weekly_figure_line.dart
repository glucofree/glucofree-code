import 'package:flutter/material.dart';
import 'package:insulink/src/base/change_chip.dart';
import 'package:insulink/src/base/key_value_row.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/theme/insulink_theme.dart';

/// Which way of a change is the good one.
enum WeeklyDirection {
  /// More is better (time in range, steps).
  upIsGood,

  /// Less is better (lows, average glucose).
  downIsGood,

  /// Neither (insulin, carbs): the change is shown without a verdict.
  neutral,
}

/// One figure of the weekly review: this week's value, the week before's, how
/// to write either, and which way is the good one.
class WeeklyFigureLine {
  const WeeklyFigureLine({
    required this.labelKey,
    required this.current,
    required this.previous,
    required this.format,
    this.direction = WeeklyDirection.neutral,
  });

  final String labelKey;
  final num? current;
  final num? previous;

  /// Writes a value (or the size of a change) with its unit.
  final String Function(num value) format;
  final WeeklyDirection direction;
}

/// A [WeeklyFigureLine] as a key/value row, the change against the week
/// before as a [ChangeChip] beside the value. No chip without a week to compare
/// with, nor for a change too small to show in the figure's own precision.
class WeeklyFigureRow extends StatelessWidget {
  const WeeklyFigureRow(this.line, {super.key});

  final WeeklyFigureLine line;

  @override
  Widget build(BuildContext context) {
    return KeyValueRow(
      label: Locales.string(context, line.labelKey),
      valueWidget: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          ?WeeklyChange(line).chip(),
          Text(
            line.format(line.current!),
            style: InkText.row.copyWith(color: context.ink.text),
          ),
        ],
      ),
    );
  }
}

/// The change of a [WeeklyFigureLine] against the week before.
class WeeklyChange {
  const WeeklyChange(this.line);

  final WeeklyFigureLine line;

  /// The chip, or null when there is nothing to compare or nothing changed.
  ChangeChip? chip() {
    final current = line.current;
    final previous = line.previous;
    if (current == null || previous == null) {
      return null;
    }
    final delta = current - previous;
    final label = line.format(delta.abs());
    if (label == line.format(0)) {
      return null;
    }
    return ChangeChip(
      label: label,
      up: delta > 0,
      bad: (delta > 0) == (line.direction == WeeklyDirection.downIsGood),
      neutral: line.direction == WeeklyDirection.neutral,
    );
  }
}
