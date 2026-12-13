import 'dart:async';

import 'package:flutter/material.dart';
import 'package:insulink/src/pump/pod_activation_controller.dart';
import 'package:insulink/src/pump/pod_activation_bar.dart';

/// The bar under the priming stage.
///
/// Running while the pod is found and paired, then filling over the time the
/// pod itself says its priming takes (its pulse count at its pulse rate). The
/// pod reports nothing while it primes, so this is an estimate, held short of
/// full until the pod confirms it is done.
class PodPrimingProgress extends StatefulWidget {
  const PodPrimingProgress({super.key, required this.controller});

  final PodActivationController controller;

  /// Where the estimate stops until the pod confirms, so a pod that takes
  /// longer than its own figure never shows a full bar that is still waiting.
  static const double estimateCeiling = 0.95;

  @override
  State<PodPrimingProgress> createState() => _PodPrimingProgressState();
}

class _PodPrimingProgressState extends State<PodPrimingProgress> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PodActivationBar(value: _fraction);
  }

  /// The share of the priming time that has passed, or null (an indeterminate
  /// bar) while there is no start or no duration to measure against.
  double? get _fraction {
    final startedAt = widget.controller.primingStartedAt;
    final facts = widget.controller.facts;
    if (startedAt == null || facts == null) {
      return null;
    }
    final total = facts.deliveryTimeFor(facts.primePulses).inMilliseconds;
    if (total <= 0) {
      return null;
    }
    final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
    return (elapsed / total).clamp(0.0, PodPrimingProgress.estimateCeiling);
  }
}
