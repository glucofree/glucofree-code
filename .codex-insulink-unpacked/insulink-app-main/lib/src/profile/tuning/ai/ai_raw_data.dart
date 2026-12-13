import 'package:insulink/src/profile/tuning/tuning_sources.dart';

/// Every glucose reading and meal of the review window, compact enough for the
/// request: glucose on a five-minute grid from [TuningSources.from] (null where
/// no reading fell), each meal with its minute offset, carbohydrates and bolus.
/// Times are minutes since the window's start in local time, so the model can
/// tell the hour of day without a time zone. No meal names leave the phone.
class AiRawData {
  const AiRawData(this.sources);

  final TuningSources sources;

  static const stepMinutes = 5;

  int get _startMinute =>
      sources.from.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;

  Map<String, Object> toJson() => {
    'start_local': sources.from.toIso8601String(),
    'glucose_step_min': stepMinutes,
    'glucose_mgdl': _glucose(),
    'meals': _meals(),
  };

  List<int?> _glucose() {
    final slots = List<int?>.filled(
      sources.now.difference(sources.from).inMinutes ~/ stepMinutes + 1,
      null,
    );
    final end = _startMinute + slots.length * stepMinutes;
    for (final entry in sources.archive.entries) {
      if (entry.key >= _startMinute && entry.key < end) {
        slots[(entry.key - _startMinute) ~/ stepMinutes] = entry.value;
      }
    }
    return slots;
  }

  List<Map<String, Object>> _meals() => [
    for (final meal in sources.meals)
      if (!meal.time.isBefore(sources.from))
        {
          'minute': meal.time.difference(sources.from).inMinutes,
          'carbs_g': meal.carbs,
          'bolus_u': meal.bolus,
        },
  ];
}
