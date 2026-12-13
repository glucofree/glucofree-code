import 'package:insulink/src/google_health/google_health_models.dart';

/// Folds days from elsewhere into the day archive without ever erasing a
/// metric the archive already holds.
///
/// Health Connect answers a failed read with an empty list (the `health`
/// plugin swallows every exception), so a missing metric in a fresh read is not
/// evidence that the metric is gone. Replacing whole days used to let one
/// failed sleep read wipe the stored sleep of every day that still got a
/// resting pulse, and the full-replace account sync then carried the loss to
/// the server. So the merge works per metric: a value only ever replaces a
/// value, never a gap.
class GoogleHealthArchiveMerge {
  const GoogleHealthArchiveMerge(this.archive);

  final List<GoogleHealthDay> archive;

  /// Days just read from Health Connect: their values win, a metric they lack
  /// keeps the archived one.
  List<GoogleHealthDay> withFresh(List<GoogleHealthDay> fresh) => _combine(
    fresh,
    (archived, incoming) =>
        _layer(_keepCompleteNight(incoming, archived), archived),
  );

  /// Days pulled from the account: they only fill what this device lacks, so a
  /// night read here whose push never landed survives the older account copy.
  List<GoogleHealthDay> withAccount(List<GoogleHealthDay> account) =>
      _combine(account, (archived, incoming) => _layer(archived, incoming));

  /// The archive with [incoming] folded in by date, sorted by date.
  List<GoogleHealthDay> _combine(
    List<GoogleHealthDay> incoming,
    GoogleHealthDay Function(GoogleHealthDay, GoogleHealthDay) pick,
  ) {
    final byKey = {for (final day in archive) day.dateKey: day};
    for (final day in incoming) {
      final archived = byKey[day.dateKey];
      byKey[day.dateKey] = archived == null ? day : pick(archived, day);
    }
    return byKey.values.toList()
      ..sort((first, second) => first.dateKey.compareTo(second.dateKey));
  }

  /// [incoming] without its stages when they look like a partial read of the
  /// archived night: the same night (the timelines overlap), a stage the
  /// archive holds is missing, and fewer minutes in all. Each stage type is a
  /// read of its own, and the plugin answers a failed one with an empty list,
  /// so this is the only sign of one stage read failing alone. A revised night
  /// that genuinely drops a whole stage and shrinks is rare enough to accept.
  GoogleHealthDay _keepCompleteNight(
    GoogleHealthDay incoming,
    GoogleHealthDay archived,
  ) {
    if (!_lostAStage(incoming, archived)) {
      return incoming;
    }
    return GoogleHealthDay(
      dateKey: incoming.dateKey,
      restingHr: incoming.restingHr,
      sleepMinutes: incoming.sleepMinutes,
      respiratoryRate: incoming.respiratoryRate,
    );
  }

  /// Whether [incoming]'s night is [archived]'s night with a stage gone.
  bool _lostAStage(GoogleHealthDay incoming, GoogleHealthDay archived) {
    final fresh = incoming.sleepTimeline;
    final kept = archived.sleepTimeline;
    if (fresh == null || kept == null || fresh.isEmpty || kept.isEmpty) {
      return false;
    }
    final overlaps =
        fresh.first.startMs < kept.last.endMs &&
        kept.first.startMs < fresh.last.endMs;
    final freshStages = {for (final segment in fresh) segment.stage};
    final missing = kept.any((segment) => !freshStages.contains(segment.stage));
    final shorter =
        (incoming.sleepStages?.total ?? 0) < (archived.sleepStages?.total ?? 0);
    return overlaps && missing && shorter;
  }

  /// One day from [top]'s metrics, each gap filled from [bottom].
  GoogleHealthDay _layer(GoogleHealthDay top, GoogleHealthDay bottom) =>
      GoogleHealthDay(
        dateKey: top.dateKey,
        restingHr: top.restingHr ?? bottom.restingHr,
        sleepMinutes: top.sleepMinutes ?? bottom.sleepMinutes,
        respiratoryRate: top.respiratoryRate ?? bottom.respiratoryRate,
        sleepStages: top.sleepStages ?? bottom.sleepStages,
        sleepTimeline: top.sleepTimeline ?? bottom.sleepTimeline,
      );
}
