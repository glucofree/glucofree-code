/// One calendar week, Monday 00:00 up to (not including) the next Monday 00:00,
/// in local time.
///
/// Both ends are rebuilt from the calendar date (`DateTime(year, month, day)`)
/// rather than by adding seven days of [Duration]: a week holding a daylight
/// saving change is 167 or 169 hours long, and an absolute step would shift
/// every later week off midnight by that hour (docs/DAYLIGHT_SAVING.md).
class StatsWeek {
  StatsWeek.containing(DateTime moment)
    : start = DateTime(
        moment.year,
        moment.month,
        moment.day - (moment.weekday - DateTime.monday),
      );

  /// The newest week that is over at [now]: the one before the running week.
  factory StatsWeek.lastCompleted(DateTime now) =>
      StatsWeek.containing(now).previous;

  /// Monday 00:00 local time.
  final DateTime start;

  /// The next Monday 00:00 local time, the first moment outside this week.
  DateTime get end => DateTime(start.year, start.month, start.day + 7);

  /// The last minute inside this week, for the minute-inclusive archive reads.
  DateTime get lastMinute => end.subtract(const Duration(minutes: 1));

  /// Sunday, the last calendar day of this week.
  DateTime get lastDay => DateTime(start.year, start.month, start.day + 6);

  StatsWeek get previous =>
      StatsWeek.containing(DateTime(start.year, start.month, start.day - 7));

  StatsWeek get next =>
      StatsWeek.containing(DateTime(start.year, start.month, start.day + 7));

  /// Whether [moment] falls inside this week.
  bool contains(DateTime moment) =>
      !moment.isBefore(start) && moment.isBefore(end);

  /// Whether the day named by a "yyyy-MM-dd" key (padded or not, as the
  /// activity and health archives write them) falls inside this week.
  bool containsDateKey(String dateKey) {
    final parts = dateKey.split('-').map(int.tryParse).toList();
    if (parts.length != 3 || parts.contains(null)) {
      return false;
    }
    return contains(DateTime(parts[0]!, parts[1]!, parts[2]!));
  }

  /// A stable name for this week, to remember which one was announced.
  String get key => '${start.year}-${start.month}-${start.day}';

  @override
  bool operator ==(Object other) => other is StatsWeek && other.start == start;

  @override
  int get hashCode => start.hashCode;
}
