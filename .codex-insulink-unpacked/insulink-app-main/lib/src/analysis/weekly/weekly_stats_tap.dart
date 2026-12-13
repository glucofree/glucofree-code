import 'package:flutter/foundation.dart';

/// A tap on the weekly summary notification: the user wants the weekly review.
///
/// UI-free for the reason [DetectedTrainingTap] is: the tap lands in a
/// notification callback without a widget tree, possibly before there is one,
/// and `main.dart` (which holds the navigator) opens the page once it can.
class WeeklyStatsTap {
  /// True from the tap until the page has been opened.
  static final ValueNotifier<bool> requested = ValueNotifier(false);
}
