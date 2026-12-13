import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/basal_suggestion.dart';
import 'package:insulink/src/profile/tuning/tuning_hour.dart';
import 'package:insulink/src/profile/tuning/tuning_model.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';

/// The basal analysis over [sources], against the schedule now running.
///
/// Shared by the basal suggestion card and the weekly check in the service
/// isolate, so a notification never announces a change the card then does not
/// find. Every hour with readings at both ends counts; what food and bolus
/// insulin did in it is measured by [TuningModel] and subtracted rather than
/// disqualifying it (`docs/TUNING.md`).
class BasalCheck {
  const BasalCheck({
    required this.sources,
    required this.bolus,
    required this.basal,
  });

  final TuningSources sources;
  final ProfileBolusState bolus;
  final ProfileBasalState basal;

  /// One entry per hour of the day with enough data, changed or not.
  List<HourSuggestion> hours() {
    return BasalSuggestion(
      correctionSchedule: bolus.correctionSchedule,
      carbSchedule: bolus.carbSchedule,
      currentRates: basal.active.rates,
    ).from(_measuredHours());
  }

  /// Whether the running schedule was changed inside the analysis period, which
  /// is the usual reason a freshly adopted proposal has nothing to say yet.
  bool get changedRecently {
    final since = basal.runningSince;
    return since != null && since.isAfter(sources.from);
  }

  /// Only hours the RUNNING schedule actually ran. What this measures is
  /// glucose drifting under given rates, so hours from before the last change
  /// describe a schedule that no longer exists: adding their drift to the rates
  /// that already carry it is how pressing the button twice walked somebody's
  /// basal away from them.
  List<TuningHour> _measuredHours() {
    return TuningHourFinder(
      model: TuningModel(insulinDuration: bolus.insulinDuration),
    ).find(
      from: changedRecently ? basal.runningSince! : sources.from,
      to: sources.now,
      meals: sources.meals,
      glucoseAt: sources.glucoseAt,
      automationExcessAt: sources.automationExcessAt,
    );
  }
}
