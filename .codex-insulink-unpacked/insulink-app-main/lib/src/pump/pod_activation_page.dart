import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:insulink/src/profile/security/profile_security_state.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/pump/cannula_countdown_view.dart';
import 'package:insulink/src/pump/pod_activation_actions.dart';
import 'package:insulink/src/pump/pod_activation_controller.dart';
import 'package:insulink/src/pump/pod_activation_exit.dart';
import 'package:insulink/src/pump/pod_activation_stage_view.dart';
import 'package:insulink/src/pump/pod_basal_adapter.dart';
import 'package:insulink/src/pump/pod_controller.dart';
import 'package:insulink/src/pump/pump_notice.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Opens the activation wizard.
///
/// The cannula confirmation is wired in here, at the point where a
/// [BuildContext] exists to prompt with. See [CannulaConfirmation] for why it is
/// asked at the button but consumed at the command.
Future<void> openPodActivation(BuildContext context) async {
  final controller = context.read<PodController>();
  final confirmation = CannulaConfirmation(
    reason: Locales.string(context, 'pump.activate.confirm_reason'),
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ChangeNotifierProvider<CannulaConfirmation>.value(
        value: confirmation,
        child: ChangeNotifierProvider(
          create: (_) => PodActivationController(
            store: controller.store,
            confirmCannulaInsertion: confirmation.consume,
          )..restoreStage(),
          child: const PodActivationPage(),
        ),
      ),
    ),
  );
  // The wizard wrote through the same store, but nothing would tell the page
  // behind it to look again — it would keep showing "no pod" until rebuilt.
  await controller.adoptActivatedPod();
}

/// Walks the user through starting a pod: acknowledge the binding, prime it off
/// the body, attach it, then let it start delivering.
///
/// The wizard never skips its own stages even when the protocol could continue
/// unattended — the pause at [PodActivationStage.attachPod] exists because the
/// pod has to physically move onto the body between the two halves, and no state
/// machine can know that happened.
///
/// It can always be left, including mid-search: [PodActivationExit] warns first
/// and stops the attempt cleanly, and the durable record means coming back
/// resumes rather than restarts.
class PodActivationPage extends StatefulWidget {
  const PodActivationPage({super.key});

  @override
  State<PodActivationPage> createState() => _PodActivationPageState();
}

class _PodActivationPageState extends State<PodActivationPage> {
  /// The screen stays on for the whole wizard. Priming alone runs close to a
  /// minute with nothing to tap, and a phone that sleeps mid-activation drops
  /// the link to a pod that is being filled or has a needle to drive.
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    WidgetsBinding.instance.addPostFrameCallback((_) => _primeRightAway());
  }

  /// Starts finding and priming the pod as the wizard opens: the tap on
  /// "Activate pod" is the consent, so there is no second page asking for it.
  /// Not when the basal profile cannot be programmed, so the problem is shown
  /// before a pod is bound, and not for a pod already primed.
  void _primeRightAway() {
    final controller = context.read<PodActivationController>();
    if (controller.stage == PodActivationStage.explaining &&
        _basal(context, listen: false).isProgrammable) {
      controller.primePod();
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PodActivationController>();
    final basal = _basal(context);
    return PopScope(
      canPop: !controller.isBusy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          PodActivationExit(controller).leave(context);
        }
      },
      child: _scaffold(context, controller, basal),
    );
  }

  Widget _scaffold(
    BuildContext context,
    PodActivationController controller,
    PodBasalAdapter basal,
  ) {
    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        title: LocaleText('pump.activate.title'),
        leading: IconButton(
          icon: const Icon(PhosphorIconsBold.arrowLeft),
          onPressed: () => PodActivationExit(controller).leave(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: CannulaCountdownView(
                    orElse: PodActivationStageView(
                      controller: controller,
                      basalProblem: basal.problem,
                    ),
                  ),
                ),
              ),
              ..._notices(controller),
              const SizedBox(height: 12),
              PodActivationActions(controller: controller, basal: basal),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _notices(PodActivationController controller) {
    final failureKey = controller.failureKey;
    return [
      if (controller.wasCancelled) const PumpNotice.declined(),
      if (failureKey != null)
        PumpNotice.problem(failureKey)
      else if (controller.failure != null)
        PumpNotice.failure(controller.failure!),
    ];
  }

  /// The pod schedule from the user's active basal profile.
  ///
  /// Converted up front so a profile the pod cannot hold is reported on the very
  /// first screen, rather than after the pod has already been primed and bound.
  PodBasalAdapter _basal(BuildContext context, {bool listen = true}) =>
      PodBasalAdapter(
        Provider.of<ProfileBasalState>(context, listen: listen).active,
      );
}

/// The fingerprint that releases the cannula, asked at the button and spent at
/// the command.
///
/// Asking at the button is what the user expects: they tap "continue" and the
/// prompt is there, not half a minute later after a scan, a handshake and two
/// programming commands have run.
///
/// Consuming it at the command is what keeps it honest. [PodActivation] still
/// requires a confirmation callback and still refuses to move the needle without
/// one, so no path can reach the insertion unasked — and the answer is SINGLE
/// USE, so a confirmation given for one attempt cannot carry a later one.
///
/// A given answer starts a countdown of [countdownSeconds] together with the
/// insertion command, one buzz a second and a strong one at zero, when the pod
/// fires the needle, so the wearer knows the exact moment instead of bracing for
/// an unknown few seconds after the count.
class CannulaConfirmation extends ChangeNotifier {
  CannulaConfirmation({required this.reason, ProfileSecurityState? security})
    : _security = security ?? ProfileSecurityState();

  /// What the biometric sheet says it is for.
  final String reason;

  final ProfileSecurityState _security;

  bool _armed = false;
  bool _asking = false;

  /// Whether the prompt is already out, so a second tap on the button does not
  /// raise a second one next to it.
  bool get isAsking => _asking;

  /// How long the pod takes from the insertion command to the needle going in.
  /// The countdown runs alongside the command, so zero is the moment it fires.
  ///
  /// ponytail: one figure measured by hand on a DASH pod; tune it here if the
  /// needle lands before or after zero.
  static const countdownSeconds = 5;

  /// Seconds until the cannula goes in, null outside the countdown.
  int? secondsLeft;

  /// Prompts now. Biometric only, no PIN fallback: driving a needle into the body
  /// is not something a pocket-tap should be able to do.
  Future<bool> ask() async {
    _asking = true;
    try {
      _armed = await _security.confirm(GuardedAction.cannula, reason);
    } finally {
      _asking = false;
    }
    return _armed;
  }

  /// Hands the answer to the one command that needs it, and forgets it. A yes
  /// starts the countdown and returns at once, so the command goes out while it
  /// runs and the count reaches zero as the pod drives the needle in.
  Future<bool> consume() async {
    final armed = _armed;
    _armed = false;
    if (armed) {
      unawaited(_countDown());
    }
    return armed;
  }

  Future<void> _countDown() async {
    for (var left = countdownSeconds; left > 0; left--) {
      secondsLeft = left;
      notifyListeners();
      await HapticFeedback.selectionClick();
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    secondsLeft = null;
    notifyListeners();
    await HapticFeedback.heavyImpact();
  }
}
