import 'package:flutter/material.dart';
import 'package:insulink/src/pump/pod_activation_controller.dart';
import 'package:insulink/src/pump/pod_activation_page.dart';
import 'package:insulink/src/pump/pod_basal_adapter.dart';
import 'package:provider/provider.dart';

/// Phase two from the user's tap: the fingerprint, the delivery, and closing the
/// wizard once the pod runs.
///
/// One path for the first start AND for a retry. A retry used to skip the
/// fingerprint, so a pod that still needed its cannula answered the tap with a
/// "not confirmed" notice and sent the user back to tap continue again.
class PodActivationStart {
  const PodActivationStart({required this.controller, required this.basal});

  final PodActivationController controller;
  final PodBasalAdapter basal;

  /// Asks for the fingerprint FIRST, then starts.
  ///
  /// The other way round is what the protocol wants, the confirmation belongs
  /// immediately before the command, but it left the user waiting through a
  /// scan, a handshake and two programming commands before the prompt appeared.
  /// [CannulaConfirmation] bridges the two: asked here, spent there, single use.
  ///
  /// A tap while the prompt is already out is ignored, so a double tap cannot
  /// start the delivery twice.
  Future<void> run(BuildContext context) async {
    final confirmation = context.read<CannulaConfirmation>();
    if (confirmation.isAsking) {
      return;
    }
    if (!await confirmation.ask()) {
      controller.reportCannulaDeclined();
      return;
    }
    await controller.startDelivery(basal.program);
    if (!controller.closesBySelf) {
      return;
    }
    await Future<void>.delayed(doneScreenFor);
    if (context.mounted) {
      _closeWhenRunning(context);
    }
  }

  /// How long "Pod is running" stays up before the wizard closes by itself.
  static const doneScreenFor = Duration(seconds: 3);

  /// Returns to the pump page, which shows the running pod, once "Pod is
  /// running" has been seen, so "Done" need not be tapped. Stays when there is
  /// something to read (a failed backup lands in those seconds too), and never
  /// pops a route the user has already left.
  void _closeWhenRunning(BuildContext context) {
    final route = ModalRoute.of(context);
    if (controller.closesBySelf && route != null && route.isCurrent) {
      Navigator.of(context).pop();
    }
  }
}
