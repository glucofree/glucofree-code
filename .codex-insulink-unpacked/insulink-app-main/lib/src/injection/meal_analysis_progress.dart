import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:insulink/src/injection/photo_estimate_step.dart';

/// What the user waits on while a meal's photos are analysed, for the progress
/// bar in the camera's foot and the foods appearing over the photo: first the
/// share uploaded, then the server's step ([PhotoEstimateStep]), asked for
/// every [_interval] once the upload is through, with the time the server
/// expects the run to take. Between two answers the elapsed time runs on
/// locally, so the bar moves smoothly instead of jumping once a second.
///
/// The upload takes the first [uploadShare] of the bar and the analysis the
/// rest; the bar stops at [_ceiling] until the answer is in, so a run that
/// takes longer than expected never shows a full bar that does not end.
class MealAnalysisProgress extends ChangeNotifier {
  static const _interval = Duration(seconds: 1);
  static const _tick = Duration(milliseconds: 200);
  static const uploadShare = 0.15;
  static const _ceiling = 0.95;

  double _uploaded = 0;
  PhotoEstimateStep? _step;
  DateTime? _stepArrived;
  final List<String> foods = [];
  Timer? _poll;
  Timer? _ticker;
  bool _asking = false;
  bool _disposed = false;

  PhotoEstimateStep? get step => _step;

  bool get uploading => _uploaded < 1;

  /// The share uploaded, from 0 to 1.
  double get uploaded => _uploaded;

  /// Starts asking the server for the step and redrawing the bar.
  void start(BuildContext context) {
    _poll = Timer.periodic(_interval, (_) => _ask(context));
    _ticker = Timer.periodic(_tick, (_) => notifyListeners());
  }

  void onUploaded(double share) {
    _uploaded = share;
    notifyListeners();
  }

  /// Takes a step the server answered, and the food it names when it looks at
  /// one, once per food, in the order the model wrote them.
  void receive(PhotoEstimateStep step) {
    _step = step;
    _stepArrived = DateTime.now();
    if (step.step == 'estimating' &&
        step.detail.isNotEmpty &&
        !foods.contains(step.detail)) {
      foods.add(step.detail);
    }
    notifyListeners();
  }

  /// How far the whole wait is, from 0 to [_ceiling].
  double get fraction {
    final elapsed = _elapsedMs;
    final expected = _step?.expectedMs;
    if (uploading) {
      return uploadShare * _uploaded;
    }
    if (elapsed == null || expected == null || expected <= 0) {
      return uploadShare;
    }
    final analysed = (1 - uploadShare) * elapsed / expected;
    return math.min(_ceiling, uploadShare + analysed);
  }

  /// Whole seconds still expected; null while unknown, 0 once overdue.
  int? get remainingSeconds {
    final elapsed = _elapsedMs;
    final expected = _step?.expectedMs;
    if (uploading || elapsed == null || expected == null) {
      return null;
    }
    return math.max(0, ((expected - elapsed) / 1000).ceil());
  }

  /// The server's elapsed time, run on by the time since it answered.
  int? get _elapsedMs {
    final elapsed = _step?.elapsedMs;
    final arrived = _stepArrived;
    if (elapsed == null || arrived == null) {
      return null;
    }
    return elapsed + DateTime.now().difference(arrived).inMilliseconds;
  }

  /// Skips a tick while the upload runs or the previous answer is still on its
  /// way, so a slow network never stacks requests.
  Future<void> _ask(BuildContext context) async {
    if (_asking || uploading) {
      return;
    }
    _asking = true;
    final next = await PhotoEstimateStep.request(context);
    _asking = false;
    if (!_disposed && next != null) {
      receive(next);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _ticker?.cancel();
    super.dispose();
  }
}
