// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'care_data.dart';
import 'glucose.dart';

const _minuteMs = 60000;
const _maxReadingGap = Duration(minutes: 7);
const careGmiPeriods = [7, 14, 30, 90];
const careGmiMinimumCoverage = 70;

class CareGmiEstimate {
  const CareGmiEstimate({
    required this.coveragePercent,
    required this.gmiPercent,
  });

  final double coveragePercent;
  final double? gmiPercent;
}

int _dayKey(DateTime date) => date.year * 10000 + date.month * 100 + date.day;

class CareBand {
  CareBand(this.hour, this.start, this.end, DateTime cutoff)
    : possibleMinutes = math.max(
        0,
        (end.isBefore(cutoff) ? end : cutoff).difference(start).inMinutes,
      ),
      completed = !end.isAfter(cutoff);

  final int hour;
  final DateTime start;
  final DateTime end;
  final int possibleMinutes;
  final bool completed;
  int _observedMs = 0;
  int _readingCount = 0;
  int get readingCount => _readingCount;
  int _belowMs = 0;
  int _aboveMs = 0;
  int _total = 0;
  int? _minimum;
  int? _maximum;

  void _observe(int mgDl, int ms, int low, int high) {
    _observedMs += ms;
    _total += mgDl * ms;
    if (mgDl < low) _belowMs += ms;
    if (mgDl > high) _aboveMs += ms;
    _minimum = math.min(_minimum ?? mgDl, mgDl);
    _maximum = math.max(_maximum ?? mgDl, mgDl);
  }

  int get observedMinutes => _observedMs ~/ _minuteMs;
  int? get mean => _observedMs == 0 ? null : (_total / _observedMs).round();
  int? get minimum => _minimum;
  int? get maximum => _maximum;
  double? get inRangePercent =>
      _percent(_observedMs - _belowMs - _aboveMs, _observedMs);
  double? get belowRangePercent => _percent(_belowMs, _observedMs);
  double? get aboveRangePercent => _percent(_aboveMs, _observedMs);
}

double? _percent(int numerator, int denominator) =>
    denominator == 0 ? null : numerator * 100 / denominator;

class CareReportDay {
  CareReportDay(
    this.date,
    this.bands,
    this.events,
    this.profiles,
    this.readingCount,
  );

  final DateTime date;
  final List<CareBand> bands;
  final List<CareEvent> events;
  final List<TherapyProfile> profiles;
  final int readingCount;

  int get _observedMs => bands.fold(0, (value, b) => value + b._observedMs);
  int get observedMinutes => _observedMs ~/ _minuteMs;
  int get possibleMinutes =>
      bands.fold(0, (value, b) => value + b.possibleMinutes);
  double? get inRangePercent => _percent(
    bands.fold(
      0,
      (value, b) => value + b._observedMs - b._belowMs - b._aboveMs,
    ),
    _observedMs,
  );
}

class CarePattern {
  const CarePattern({
    required this.hour,
    required this.high,
    required this.dates,
    required this.eligibleDays,
    required this.mealDays,
    required this.insulinDays,
    required this.activityDays,
    required this.symptomDays,
    required this.therapyVersions,
  });
  final int hour;
  final bool high;
  final List<DateTime> dates;
  final int eligibleDays;
  final int mealDays;
  final int insulinDays;
  final int activityDays;
  final int symptomDays;
  final int therapyVersions;

  String get topic => high
      ? 'Rivedere con il team di cura gli episodi sopra fascia e le circostanze registrate.'
      : 'Discutere con il team di cura gli episodi sotto fascia e le circostanze registrate.';
}

typedef CareHourAverage = ({int? mean, int days});

class CareReport {
  CareReport({
    required this.start,
    required this.end,
    required this.source,
    required this.simulated,
    required this.days,
    required this.patterns,
    required this.hourlyAverages,
    required this.gmiEstimates,
    required this.readings,
    required this.low,
    required this.high,
    this.notice,
  });

  final DateTime start;
  final DateTime end;
  final String source;
  final bool simulated;
  final String? notice;
  final List<CareReportDay> days;
  final List<CarePattern> patterns;
  final List<CareHourAverage> hourlyAverages;
  final Map<int, CareGmiEstimate> gmiEstimates;
  final List<GlucoseReading> readings;
  final int low;
  final int high;

  Iterable<CareBand> get _bands => days.expand((day) => day.bands);
  int get _observedMs => days.fold(0, (value, day) => value + day._observedMs);
  int get observedMinutes => _observedMs ~/ _minuteMs;
  int get possibleMinutes =>
      days.fold(0, (value, day) => value + day.possibleMinutes);
  double? get inRangePercent => _percent(
    _bands.fold(
      0,
      (value, b) => value + b._observedMs - b._belowMs - b._aboveMs,
    ),
    _observedMs,
  );
  double? get belowRangePercent =>
      _percent(_bands.fold(0, (value, b) => value + b._belowMs), _observedMs);
  double? get aboveRangePercent =>
      _percent(_bands.fold(0, (value, b) => value + b._aboveMs), _observedMs);
}

DateTime careReportStart(DateTime end) =>
    DateTime(end.year, end.month, end.day - 89);

DateTime careReportReadingStart(DateTime end) {
  final gmiStart = end.subtract(
    Duration(days: careGmiPeriods.last) + _maxReadingGap,
  );
  final calendarStart = careReportStart(end);
  return gmiStart.isBefore(calendarStart) ? gmiStart : calendarStart;
}

CareGmiEstimate _estimateGmi(
  int days,
  int endMs,
  List<int> stamps,
  Map<int, int> values,
) {
  final duration = Duration(days: days).inMilliseconds;
  final start = endMs - duration;
  var observedMs = 0;
  var weightedTotal = 0;
  for (var index = stamps.length - 2; index >= 0; index--) {
    final from = stamps[index];
    final to = stamps[index + 1];
    if (to <= start) break;
    final value = values[from]!;
    if (to - from > _maxReadingGap.inMilliseconds ||
        value < 40 ||
        value > 400) {
      continue;
    }
    final covered = to - (from < start ? start : from);
    observedMs += covered;
    weightedTotal += value * covered;
  }
  final enough = observedMs * 100 >= duration * careGmiMinimumCoverage;
  return CareGmiEstimate(
    coveragePercent: 100 * observedMs / duration,
    // Bergenstal et al., Diabetes Care 2018, doi:10.2337/dc18-1581.
    gmiPercent: enough ? 3.31 + 0.02392 * weightedTotal / observedMs : null,
  );
}

List<TherapyProfile> _profilesFor(
  DateTime start,
  DateTime end,
  List<TherapyProfile> profiles,
) {
  final prior = profiles.firstWhereOrNull(
    (profile) => !profile.effectiveAt.isAfter(start),
  );
  return [
    ?prior,
    ...profiles.reversed.where(
      (profile) =>
          profile.effectiveAt.isAfter(start) &&
          profile.effectiveAt.isBefore(end),
    ),
  ];
}

extension<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final item in this) {
      if (test(item)) return item;
    }
    return null;
  }
}

CareReport analyzeCareReport({
  required DateTime end,
  required Iterable<GlucoseReading> readings,
  required List<CareEvent> events,
  required List<TherapyProfile> profiles,
  required String source,
  required bool simulated,
  required int low,
  required int high,
  String? notice,
}) {
  final start = careReportStart(end);
  final elapsedMinutesEnd = end.millisecondsSinceEpoch ~/ _minuteMs * _minuteMs;
  final cutoff = DateTime.fromMillisecondsSinceEpoch(elapsedMinutesEnd);
  final sortedProfiles = profiles.toList()
    ..sort((a, b) => b.effectiveAt.compareTo(a.effectiveAt));
  final rangeEvents =
      events
          .where(
            (event) =>
                !event.at.isBefore(start.subtract(const Duration(hours: 3))) &&
                event.at.isBefore(end),
          )
          .toList()
        ..sort((a, b) => a.at.compareTo(b.at));
  final readingStart = careReportReadingStart(end);
  final byTimestamp = {
    for (final reading in readings)
      if (!reading.timestamp.isBefore(readingStart) &&
          !reading.timestamp.isAfter(end))
        reading.timestamp.millisecondsSinceEpoch: reading.mgDl,
  };
  final allStamps = byTimestamp.keys.toList()..sort();
  final startMs = start.millisecondsSinceEpoch;
  final endMs = end.millisecondsSinceEpoch;
  final stamps = allStamps
      .where((stamp) => stamp >= startMs && stamp < endMs)
      .toList();
  final dayHourSamples = List.generate(24, (_) => <int, (int, int)>{});
  final counts = <int, int>{};
  for (final stamp in stamps) {
    final time = DateTime.fromMillisecondsSinceEpoch(stamp);
    final day = _dayKey(time);
    final samples = dayHourSamples[time.hour];
    final value = byTimestamp[stamp]!;
    samples.update(
      day,
      (entry) => (entry.$1 + value, entry.$2 + 1),
      ifAbsent: () => (value, 1),
    );
    counts.update(day, (count) => count + 1, ifAbsent: () => 1);
  }
  final byDay = <int, CareReportDay>{};
  for (var offset = 0; offset < 90; offset++) {
    final date = DateTime(start.year, start.month, start.day + offset);
    final next = DateTime(date.year, date.month, date.day + 1);
    final until = end.isBefore(next) ? end : next;
    final key = _dayKey(date);
    byDay[key] = CareReportDay(
      date,
      [
        for (var hour = 0; hour < 24; hour += 3)
          CareBand(
            hour,
            DateTime(date.year, date.month, date.day, hour),
            DateTime(date.year, date.month, date.day, hour + 3),
            cutoff,
          ),
      ],
      rangeEvents
          .where((event) => _dayKey(event.at) == key)
          .toList(growable: false),
      _profilesFor(date, until, sortedProfiles),
      counts[key] ?? 0,
    );
  }
  for (final stamp in stamps) {
    final time = DateTime.fromMillisecondsSinceEpoch(stamp);
    byDay[_dayKey(time)]!.bands[time.hour ~/ 3]._readingCount++;
  }
  // Attribute time only between consecutive readings with no evident signal gap.
  // Time after the final reading is deliberately uncovered.
  for (var index = 0; index + 1 < stamps.length; index++) {
    var cursor = stamps[index];
    final next = stamps[index + 1];
    if (next - cursor > _maxReadingGap.inMilliseconds) continue;
    final mgDl = byTimestamp[cursor]!;
    final stop = math.min(next, elapsedMinutesEnd);
    while (cursor < stop) {
      final time = DateTime.fromMillisecondsSinceEpoch(cursor);
      final band = byDay[_dayKey(time)]!.bands[time.hour ~/ 3];
      final sliceEnd = math.min(stop, (cursor ~/ _minuteMs + 1) * _minuteMs);
      band._observe(mgDl, sliceEnd - cursor, low, high);
      cursor = sliceEnd;
    }
  }

  final patterns = <CarePattern>[];
  for (var index = 0; index < 8; index++) {
    final eligible = [
      for (final day in byDay.values)
        if (day.bands[index].completed &&
            day.bands[index].possibleMinutes > 0 &&
            day.bands[index].observedMinutes * 10 >=
                day.bands[index].possibleMinutes * 7)
          day,
    ];
    if (eligible.length < 5) continue;
    for (final elevated in [false, true]) {
      final matches = eligible.where((day) {
        final band = day.bands[index];
        return (elevated ? band._aboveMs : band._belowMs) >= 30 * _minuteMs;
      }).toList();
      if (matches.length < 3) continue;
      final counts = <String, int>{};
      final versions = <String>{};
      for (final day in matches) {
        final band = day.bands[index];
        final lookback = band.start.subtract(const Duration(hours: 3));
        final kinds = rangeEvents
            .where(
              (event) =>
                  !event.at.isBefore(lookback) && event.at.isBefore(band.end),
            )
            .map((event) => event.kind)
            .toSet();
        for (final kind in kinds) {
          counts.update(kind, (count) => count + 1, ifAbsent: () => 1);
        }
        versions.addAll(
          _profilesFor(
            band.start,
            band.end,
            sortedProfiles,
          ).map((profile) => profile.id),
        );
      }
      patterns.add(
        CarePattern(
          hour: index * 3,
          high: elevated,
          dates: matches.map((day) => day.date).toList(growable: false),
          eligibleDays: eligible.length,
          mealDays: counts['meal'] ?? 0,
          insulinDays: counts['insulin'] ?? 0,
          activityDays: counts['activity'] ?? 0,
          symptomDays: counts['symptom'] ?? 0,
          therapyVersions: versions.length,
        ),
      );
    }
  }
  patterns.sort((a, b) {
    if (a.high != b.high) return a.high ? 1 : -1;
    final frequency = (b.dates.length * a.eligibleDays).compareTo(
      a.dates.length * b.eligibleDays,
    );
    return frequency == 0 ? a.hour.compareTo(b.hour) : frequency;
  });

  return CareReport(
    start: start,
    end: end,
    source: source,
    simulated: simulated,
    notice: notice,
    days: byDay.values.toList(growable: false),
    patterns: patterns,
    hourlyAverages: List.unmodifiable(
      dayHourSamples.map((samples) {
        if (samples.isEmpty) return (mean: null, days: 0);
        final total = samples.values.fold<double>(
          0,
          (sum, day) => sum + day.$1 / day.$2,
        );
        return (mean: (total / samples.length).round(), days: samples.length);
      }),
    ),
    readings: List.unmodifiable([
      for (final stamp in stamps)
        GlucoseReading(
          DateTime.fromMillisecondsSinceEpoch(stamp),
          byTimestamp[stamp]!,
        ),
    ]),
    gmiEstimates: Map.unmodifiable({
      for (final days in careGmiPeriods)
        days: _estimateGmi(days, endMs, allStamps, byTimestamp),
    }),
    low: low,
    high: high,
  );
}
