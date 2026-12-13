import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/analysis/weekly/weekly_figure_line.dart';

WeeklyFigureLine _line(
  num? current,
  num? previous,
  WeeklyDirection direction,
) => WeeklyFigureLine(
  labelKey: 'analysis.range.in_range',
  current: current,
  previous: previous,
  format: (value) => value.round().toString(),
  direction: direction,
);

void main() {
  test('no chip without a week to compare with', () {
    expect(
      WeeklyChange(_line(70, null, WeeklyDirection.upIsGood)).chip(),
      isNull,
    );
  });

  test('no chip for a change too small for the figure to show', () {
    expect(
      WeeklyChange(_line(70.2, 69.9, WeeklyDirection.upIsGood)).chip(),
      isNull,
    );
  });

  test('a rise is good where more is better, bad where less is', () {
    final better = WeeklyChange(
      _line(74, 70, WeeklyDirection.upIsGood),
    ).chip()!;
    expect(better.up, isTrue);
    expect(better.bad, isFalse);
    expect(better.label, '4');
    final worse = WeeklyChange(_line(3, 1, WeeklyDirection.downIsGood)).chip()!;
    expect(worse.up, isTrue);
    expect(worse.bad, isTrue);
  });

  test('a fall where less is better is good, neutral stays neutral', () {
    final fewer = WeeklyChange(_line(1, 3, WeeklyDirection.downIsGood)).chip()!;
    expect(fewer.up, isFalse);
    expect(fewer.bad, isFalse);
    final insulin = WeeklyChange(
      _line(30, 40, WeeklyDirection.neutral),
    ).chip()!;
    expect(insulin.neutral, isTrue);
  });
}
