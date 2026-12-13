import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/analysis/weekly/stats_week.dart';

/// Week bucketing for the weekly review. The changeover weeks only differ from
/// any other under a zone with daylight saving: run with
/// `TZ=Europe/Berlin flutter test`, as CI does (docs/DAYLIGHT_SAVING.md).
void main() {
  bool isMondayMidnight(DateTime moment) =>
      moment.weekday == DateTime.monday &&
      moment.hour == 0 &&
      moment.minute == 0;

  test('a moment belongs to the week starting on its Monday', () {
    final week = StatsWeek.containing(DateTime(2026, 12, 3, 15, 30));
    expect(week.start, DateTime(2026, 11, 30));
    expect(week.end, DateTime(2026, 12, 7));
    expect(week.lastDay, DateTime(2026, 12, 6));
  });

  test('Monday midnight opens a week, Sunday 23:59 still closes the old', () {
    expect(
      StatsWeek.containing(DateTime(2026, 12, 7)).start,
      DateTime(2026, 12, 7),
    );
    expect(
      StatsWeek.containing(DateTime(2026, 12, 6, 23, 59)).start,
      DateTime(2026, 11, 30),
    );
  });

  test('the last completed week is the one before the running week', () {
    expect(
      StatsWeek.lastCompleted(DateTime(2026, 12, 7, 8)).start,
      DateTime(2026, 11, 30),
    );
    expect(
      StatsWeek.lastCompleted(DateTime(2026, 12, 6, 22)).start,
      DateTime(2026, 11, 23),
    );
  });

  test('contains is start inclusive and end exclusive', () {
    final week = StatsWeek.containing(DateTime(2026, 12, 3));
    expect(week.contains(week.start), isTrue);
    expect(week.contains(week.lastMinute), isTrue);
    expect(week.contains(week.end), isFalse);
    expect(
      week.contains(week.start.subtract(const Duration(minutes: 1))),
      isFalse,
    );
  });

  test('date keys match padded and unpadded, reject garbage', () {
    final week = StatsWeek.containing(DateTime(2026, 12, 3));
    expect(week.containsDateKey('2026-12-06'), isTrue);
    expect(week.containsDateKey('2026-11-30'), isTrue);
    expect(week.containsDateKey('2026-12-7'), isFalse);
    expect(week.containsDateKey('2026-12'), isFalse);
    expect(week.containsDateKey('not-a-date'), isFalse);
  });

  for (final sunday in [
    DateTime(2026, 3, 29),
    DateTime(2026, 10, 25),
    DateTime(2027, 3, 28),
    DateTime(2027, 10, 31),
  ]) {
    test('the changeover week of $sunday stays on Monday midnights', () {
      final week = StatsWeek.containing(
        DateTime(sunday.year, sunday.month, sunday.day, 12),
      );
      expect(week.start, DateTime(sunday.year, sunday.month, sunday.day - 6));
      expect(week.end, DateTime(sunday.year, sunday.month, sunday.day + 1));
      expect(isMondayMidnight(week.next.start), isTrue);
      expect(
        week.contains(DateTime(sunday.year, sunday.month, sunday.day, 23, 59)),
        isTrue,
      );
      final hours = week.end.difference(week.start).inHours;
      if (week.start.timeZoneOffset == week.end.timeZoneOffset) {
        expect(hours, 168);
      } else {
        expect(hours, anyOf(167, 169));
      }
    });
  }

  test('stepping a year either way lands on a Monday midnight every time', () {
    var forward = StatsWeek.containing(DateTime(2026, 1, 1));
    var backward = StatsWeek.containing(DateTime(2027, 12, 31));
    for (var step = 0; step < 104; step++) {
      final nextWeek = forward.next;
      final previousWeek = backward.previous;
      expect(nextWeek.start.isAfter(forward.start), isTrue);
      expect(previousWeek.start.isBefore(backward.start), isTrue);
      expect(isMondayMidnight(nextWeek.start), isTrue);
      expect(isMondayMidnight(previousWeek.start), isTrue);
      expect(nextWeek.start, forward.end);
      expect(previousWeek.end, backward.start);
      forward = nextWeek;
      backward = previousWeek;
    }
  });

  test('every hour of a year falls into exactly the week that holds it', () {
    var moment = DateTime(2026, 1, 1);
    final stop = DateTime(2027, 1, 1);
    while (moment.isBefore(stop)) {
      final week = StatsWeek.containing(moment);
      expect(week.contains(moment), isTrue, reason: '$moment');
      expect(week.previous.contains(moment), isFalse);
      expect(week.next.contains(moment), isFalse);
      moment = moment.add(const Duration(hours: 1));
    }
  });
}
