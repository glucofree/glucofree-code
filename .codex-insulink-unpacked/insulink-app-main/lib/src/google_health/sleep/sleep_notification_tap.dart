import 'package:flutter/foundation.dart';

/// A tap on the "last night" sleep summary: the user wants to see the night.
///
/// Wired like `DetectedTrainingTap`: UI-free, so `NotificationBodyTap` can hand
/// the tap over, and `main.dart` decides what opens.
class SleepNotificationTap {
  /// True while a tap waits to open the sleep page. A notifier because the tap
  /// lands in a top-level callback with no widget tree, possibly before there
  /// is one.
  static final ValueNotifier<bool> requested = ValueNotifier(false);

  static void record() {
    requested.value = true;
  }
}
