import 'dart:convert';

import 'package:flutter/foundation.dart';

/// A bolus factor that can differ by time of day: one whole-number value per
/// hour, exactly like a basal profile carries one rate per hour.
///
/// A person whose factor never changes has a FLAT schedule, which is what every
/// single value stored before schedules existed becomes on load, so nothing
/// changes for them until they edit it. See `docs/FACTOR_SCHEDULE.md`.
@immutable
class FactorSchedule {
  FactorSchedule(List<int> values)
    : assert(values.length == hoursPerDay),
      values = List<int>.unmodifiable(values);

  /// The same value for every hour of the day.
  FactorSchedule.flat(int value)
    : values = List<int>.unmodifiable(List<int>.filled(hoursPerDay, value));

  static const int hoursPerDay = 24;

  /// Index is the hour of the day on the local clock.
  final List<int> values;

  /// Reads the stored JSON list of 24 integers, or null when it is missing or
  /// not one. A partial or foreign list is refused rather than padded, so the
  /// caller falls back to the single legacy value instead of guessing hours.
  static FactorSchedule? decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (parsed is! List || parsed.length != hoursPerDay) {
      return null;
    }
    if (parsed.any((value) => value is! num)) {
      return null;
    }
    return FactorSchedule([for (final value in parsed) (value as num).round()]);
  }

  String encode() => jsonEncode(values);

  /// The value in force at [moment], by its local hour.
  int at(DateTime moment) => values[moment.hour];

  bool get isFlat => values.every((value) => value == values.first);

  int get lowest => values.reduce((low, value) => value < low ? value : low);

  int get highest =>
      values.reduce((high, value) => value > high ? value : high);

  static final List<int> allHours = List<int>.generate(
    hoursPerDay,
    (hour) => hour,
  );

  /// The rounded daily mean, written under the single legacy key for readers
  /// that only know one number.
  int get average => averageOver(allHours);

  /// The rounded mean of the values at [hours].
  int averageOver(Iterable<int> hours) =>
      (hours.fold(0, (sum, hour) => sum + values[hour]) / hours.length).round();

  /// A copy whose [hours] average [target] while keeping their shape: every one
  /// of them is scaled by the same ratio, put on the [step] grid and held to
  /// [lowest]..[highest]. Hours that were all equal become exactly [target].
  ///
  /// How a suggestion about a stretch of the day is adopted: it measured that
  /// the stretch as a whole is too strong or too weak, not how its hours relate
  /// to each other, so the shape the user drew is kept.
  FactorSchedule scaledTo(
    int target, {
    required Iterable<int> hours,
    required int step,
    required int lowest,
    required int highest,
  }) {
    final ratio = target / averageOver(hours);
    final scaled = List<int>.of(values);
    for (final hour in hours) {
      final onGrid = (values[hour] * ratio / step).round() * step;
      scaled[hour] = onGrid.clamp(lowest, highest);
    }
    return FactorSchedule(scaled);
  }

  /// A copy with [hour] set to [value].
  FactorSchedule withHour(int hour, int value) =>
      FactorSchedule(List<int>.of(values)..[hour] = value);

  /// A copy with every hour held to [lowest]..[highest].
  FactorSchedule clamped(int lowest, int highest) => FactorSchedule([
    for (final value in values) value.clamp(lowest, highest),
  ]);

  @override
  bool operator ==(Object other) =>
      other is FactorSchedule && listEquals(other.values, values);

  @override
  int get hashCode => Object.hashAll(values);
}
