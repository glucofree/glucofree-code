import 'package:flutter/foundation.dart';

/// A tap on the BODY of the "training detected" notification: the user wants to
/// see what was detected, not to confirm or reject it blind. The two buttons on
/// that notification keep doing what they did.
///
/// Deliberately UI-free, so `alarms.dart` (which runs in the service isolate)
/// can hand a tap over without dragging the page layer in. Who pushes what is
/// decided in `main.dart`, the only place that holds both the navigator and the
/// training state. [NotificationBodyTap] routes the tap here.
class DetectedTrainingTap {
  /// The training a tap asked for, or null once it has been shown.
  ///
  /// A notifier rather than a return value: the tap lands in a top-level
  /// notification callback that has no widget tree to hand it to, and possibly
  /// before there is one at all.
  static final ValueNotifier<String?> requested = ValueNotifier(null);

  /// Take the training id out of the notification payload ("id\nwritablePath",
  /// see `G7AlarmManager.notifyTrainingDetected`).
  static void record(String? payload) {
    final id = (payload ?? '').split('\n').first;
    if (id.isNotEmpty) {
      requested.value = id;
    }
  }
}
