import 'package:flutter/widgets.dart';
import 'package:insulink/src/analysis/compression/night_compression_state.dart';
import 'package:insulink/src/analysis/weekly/weekly_sources.dart';
import 'package:insulink/src/cgm/cgm_controller.dart';
import 'package:insulink/src/google_health/google_health_state.dart';
import 'package:insulink/src/nutrition/meal/meal_state.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/pump/pod_controller.dart';
import 'package:insulink/src/pump/pod_store.dart';
import 'package:insulink/src/sport/activity/sport_activity_state.dart';
import 'package:insulink/src/sport/training/cardio_training_state.dart';
import 'package:insulink/src/sport/training_state.dart';
import 'package:provider/provider.dart';

/// The [WeeklySources] the app's own states hold, watched so the page redraws
/// when any of them changes.
///
/// Glucose goes through the compression filter like on every analysis tab, so
/// a week reads the same here as in a seven day window there.
class WeeklyPageSources {
  const WeeklyPageSources();

  WeeklySources watch(BuildContext context) {
    final controller = context.watch<CgmController>();
    final compression = context.watch<NightCompressionState>();
    return WeeklySources(
      glucose: context.watch<ProfileGlucoseState>(),
      readings: (week) => compression
          .apply(controller.archiveBetween(week.start, week.lastMinute))
          .values
          .toList(),
      events: (week) => [
        for (final event in controller.eventsBetween(
          week.start,
          week.lastMinute,
        ))
          event.type,
      ],
      meals: context.watch<MealState>().meals,
      basalHours: context.watch<PodController>().store.basalHours,
      activity: context.watch<SportActivityState>().activityArchive,
      health: context.watch<GoogleHealthState>().archive,
      trainingStarts: _trainingStarts(context),
    );
  }

  List<DateTime> _trainingStarts(BuildContext context) => [
    for (final training in context.watch<CardioTrainingState>().trainings)
      DateTime.fromMillisecondsSinceEpoch(training.startMs),
    for (final session in context.watch<TrainingState>().sessions)
      DateTime.fromMillisecondsSinceEpoch(session.startedAtMs),
  ];
}
