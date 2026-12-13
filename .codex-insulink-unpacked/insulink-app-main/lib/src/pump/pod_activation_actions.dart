import 'package:flutter/material.dart';
import 'package:insulink/src/base/action_buttons.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/pump/pod_activation_controller.dart';
import 'package:insulink/src/pump/pod_activation_exit.dart';
import 'package:insulink/src/pump/pod_activation_start.dart';
import 'package:insulink/src/pump/pod_basal_adapter.dart';
import 'package:insulink/src/pump/protocol/pod_activation_state.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:insulink/src/base/button_loader.dart';

/// The buttons at the foot of the wizard, one set per stage.
///
/// Every stage offers a way onward AND a way out. The busy stages in particular:
/// they cover a scan and a priming wait, either of which can otherwise leave the
/// user watching a spinner that answers nothing.
class PodActivationActions extends StatelessWidget {
  const PodActivationActions({
    super.key,
    required this.controller,
    required this.basal,
  });

  final PodActivationController controller;
  final PodBasalAdapter basal;

  @override
  Widget build(BuildContext context) {
    if (controller.isBusy) {
      return _busy(context);
    }
    return switch (controller.stage) {
      PodActivationStage.explaining => _primary(
        labelKey: 'pump.activate.start',
        icon: PhosphorIconsBold.magnifyingGlass,
        onPressed: basal.isProgrammable ? controller.primePod : null,
      ),
      PodActivationStage.attachPod => _primary(
        labelKey: 'pump.activate.attached',
        icon: PhosphorIconsBold.fingerprint,
        onPressed: basal.isProgrammable ? () => _start.run(context) : null,
      ),
      PodActivationStage.running => _primary(
        labelKey: 'pump.activate.done',
        icon: PhosphorIconsBold.check,
        onPressed: () => Navigator.of(context).pop(),
      ),
      PodActivationStage.failed => _afterFailure(context),
      _ => _busy(context),
    };
  }

  /// The spinner paired with a way out, disabled once the stop is under way so it
  /// cannot be asked for twice.
  Widget _busy(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _BusyButton(),
        const SizedBox(height: 10),
        SecondaryActionButton(
          labelKey: controller.isStopping
              ? 'pump.activate.stopping'
              : 'pump.activate.stop',
          icon: PhosphorIconsBold.x,
          onPressed: controller.isStopping
              ? null
              : () => PodActivationExit(controller).confirmStopping(context),
        ),
      ],
    );
  }

  /// After a failure the user gets both ways forward: try the same pod again, or
  /// give up on it. A retry resumes rather than restarting, so it cannot
  /// re-deliver the priming insulin.
  Widget _afterFailure(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _primary(
          labelKey: 'pump.activate.retry',
          icon: PhosphorIconsBold.arrowsClockwise,
          onPressed: () => _retry(context),
        ),
        const SizedBox(height: 10),
        DangerActionButton(
          labelKey: 'pump.activate.discard',
          icon: PhosphorIconsBold.trash,
          onPressed: controller.discardAttempt,
        ),
      ],
    );
  }

  PodActivationStart get _start =>
      PodActivationStart(controller: controller, basal: basal);

  /// Retries the phase that failed. Phase two goes through the same start as
  /// the attach button, so it asks for the fingerprint itself instead of
  /// answering the retry with a "not confirmed" notice.
  void _retry(BuildContext context) {
    if (controller.storedStep.isBefore(PodActivationStep.primed)) {
      controller.primePod();
      return;
    }
    _start.run(context);
  }

  Widget _primary({
    required String labelKey,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
      onPressed: onPressed,
      icon: Icon(icon),
      label: LocaleText(labelKey),
    );
  }
}

/// A disabled button with a spinner, shown while the pod is being talked to.
class _BusyButton extends StatelessWidget {
  const _BusyButton();

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
      onPressed: null,
      icon: const ButtonLoader(),
      label: LocaleText('pump.activate.working'),
    );
  }
}
