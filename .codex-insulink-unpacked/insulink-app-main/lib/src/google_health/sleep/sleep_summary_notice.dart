import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/profile/notifications/notification_setting.dart';

/// Says once per night that last night's sleep arrived: "Last night: you slept
/// 7 h 12 min". Fed by every background import; only a night that ended today
/// and has not been told yet is posted, so an old night that turns up late,
/// or the same night read again, stays quiet.
class SleepSummaryNotice {
  SleepSummaryNotice(this._post);

  static const _toldKey = 'sleep_summary_told';

  /// Anything shorter is a nap, not the night the summary is about.
  static const _minimumMinutes = 120;

  /// The hour before which an ending night is taken as interrupted.
  static const _earliestWake = 4;

  /// Posts the notification; false when silent mode held it back, so the night
  /// is not marked as told.
  final Future<bool> Function(int minutes) _post;

  /// Offers today's night from [archive]. Quiet when [shown], the archive the
  /// app already displayed, holds it: the user has seen the night there.
  Future<void> offer(
    List<GoogleHealthDay> archive, {
    List<GoogleHealthDay> shown = const [],
    DateTime? now,
  }) async {
    final today = now ?? DateTime.now();
    final night = _lastNight(archive, today);
    if (night == null ||
        _lastNight(shown, today) != null ||
        !await NotificationSetting.sleepSummary.load()) {
      return;
    }
    const storage = FlutterSecureStorage();
    if (await storage.read(key: _toldKey) == night.dateKey) {
      return;
    }
    if (await _post(night.sleepMinutes!)) {
      await storage.write(key: _toldKey, value: night.dateKey);
    }
  }

  /// Today's night, when the archive holds one long enough to be a night.
  GoogleHealthDay? _lastNight(List<GoogleHealthDay> archive, DateTime now) {
    final today = _dateKey(now);
    for (final day in archive) {
      if (day.dateKey == today &&
          (day.sleepMinutes ?? 0) >= _minimumMinutes &&
          _endedInTheMorning(day)) {
        return day;
      }
    }
    return null;
  }

  /// A night that ends before [_earliestWake] is likely its first half, cut by
  /// waking up: reporting it would tell a short night and never the real one.
  /// Without a timeline the end is unknown, and the night is taken as it is.
  bool _endedInTheMorning(GoogleHealthDay day) {
    final timeline = day.sleepTimeline;
    if (timeline == null || timeline.isEmpty) {
      return true;
    }
    final end = DateTime.fromMillisecondsSinceEpoch(timeline.last.endMs);
    return end.hour >= _earliestWake;
  }

  String _dateKey(DateTime time) {
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    return '${time.year}-$month-$day';
  }
}
