import 'package:flutter/material.dart';
import 'package:insulink/src/pump/pod_activation_bar.dart';
import 'package:insulink/src/pump/pod_activation_start.dart';

/// The bar under "Pod is running" that drains over the seconds before the
/// wizard closes by itself, so the page leaving is announced rather than a
/// surprise. With reduced motion it stays still and the page still closes.
class PodRunningCountdown extends StatelessWidget {
  const PodRunningCountdown({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const PodActivationBar(value: 1);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: PodActivationStart.doneScreenFor,
      builder: (context, remaining, _) => PodActivationBar(value: remaining),
    );
  }
}
