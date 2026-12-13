import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/profile/tuning/ai/block_stats.dart';
import 'package:insulink/src/profile/tuning/basal_check.dart';
import 'package:insulink/src/profile/tuning/ai/ai_raw_data.dart';
import 'package:insulink/src/profile/tuning/day_block.dart';
import 'package:insulink/src/profile/tuning/factor_check.dart';
import 'package:insulink/src/profile/tuning/tuning_dose.dart';
import 'package:insulink/src/profile/tuning/tuning_model.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';

/// The body of `POST /v1/settings/ai_suggestions`: the settings in use, what
/// glucose did per stretch of the day, and the deterministic suggestions, so
/// the model comments on measured numbers instead of inventing its own
/// (`docs/AI_SUGGESTIONS.md`), plus every reading and meal of the window
/// ([AiRawData]). No meal names, photos or identities go out.
class AiSuggestionRequest {
  const AiSuggestionRequest({
    required this.sources,
    required this.bolus,
    required this.basal,
    required this.glucose,
    required this.locale,
  });

  final TuningSources sources;
  final ProfileBolusState bolus;
  final ProfileBasalState basal;
  final ProfileGlucoseState glucose;
  final String locale;

  /// The setting names the contract uses for the app's own keys.
  static const settingNames = {
    'correction': 'correction_factor',
    'carb': 'carb_ratio',
    'duration': 'insulin_duration',
  };

  Map<String, Object> toJson() => {
    'locale': locale,
    'settings': _settings(),
    'stats': {
      for (final period in DayBlock.values)
        period.name: BlockStats(
          period: period,
          sources: sources,
          doses: _doses(),
        ).toJson(),
    },
    'deterministic': _deterministic(),
    'raw': AiRawData(sources).toJson(),
  };

  Map<String, Object> _settings() => {
    'basal': basal.active.rates,
    'carb_ratio': bolus.carbSchedule.values,
    'correction_factor': bolus.correctionSchedule.values,
    'target': {'low': glucose.targetLow, 'high': glucose.targetHigh},
    'insulin_duration_h': bolus.insulinDurationH,
  };

  List<TuningDose> _doses() =>
      TuningDoseFinder(
        model: TuningModel(insulinDuration: bolus.insulinDuration),
      ).find(
        from: sources.from,
        to: sources.now,
        meals: sources.meals,
        glucoseAt: sources.glucoseAt,
        automationExcessAt: sources.automationExcessAt,
      );

  Map<String, Object> _deterministic() => {
    'basal': [
      for (final hour in BasalCheck(
        sources: sources,
        bolus: bolus,
        basal: basal,
      ).hours())
        {
          'hour': hour.hour,
          'current': hour.current,
          'suggested': hour.suggested,
          'samples': hour.samples,
        },
    ],
    'factors': [
      for (final proposal in FactorCheck(
        sources: sources,
        bolus: bolus,
      ).proposals())
        {
          'setting': settingNames[proposal.setting] ?? proposal.setting,
          'block': ?proposal.period?.name,
          'current': proposal.suggestion.current,
          'suggested': proposal.suggestion.suggested,
          'samples': proposal.suggestion.samples,
          'measured': proposal.suggestion.measured,
        },
    ],
  };
}
