import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/nutrition/meal/meal_store.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/basal_check.dart';
import 'package:insulink/src/profile/tuning/factor_check.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';
import 'package:insulink/src/pump/pod_store.dart';

/// Both suggestions at once, for the weekly check: whether either would offer
/// a change if the user opened it now.
class SettingsCheck {
  const SettingsCheck({
    required this.sources,
    required this.bolus,
    required this.basal,
  });

  /// From the stores the providers sit on, for the service isolate, which has
  /// no providers.
  static Future<SettingsCheck> load(CgmStore store, DateTime now) async {
    final pod = await PodStore.open();
    return SettingsCheck(
      sources: TuningSources(
        archive: store.archiveRange(now.subtract(TuningSources.window), now),
        meals: await const MealStore().loadMeals(),
        automationExcessAt: pod.automationExcessInHour,
        now: now,
      ),
      bolus: await ProfileBolusState.load(),
      basal: await ProfileBasalState.load(),
    );
  }

  final TuningSources sources;
  final ProfileBolusState bolus;
  final ProfileBasalState basal;

  bool get hasNews => _basalChanges || _factorChanges;

  bool get _basalChanges => BasalCheck(
    sources: sources,
    bolus: bolus,
    basal: basal,
  ).hours().any((hour) => hour.isChange);

  bool get _factorChanges => FactorCheck(
    sources: sources,
    bolus: bolus,
  ).proposals().any((proposal) => proposal.suggestion.isChange);
}
