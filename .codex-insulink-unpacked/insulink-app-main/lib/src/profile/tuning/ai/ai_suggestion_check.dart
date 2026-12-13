import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_reply.dart';
import 'package:insulink/src/profile/tuning/day_block.dart';

/// An AI suggestion as the card shows it, after [AiSuggestionCheck].
typedef CheckedAiSuggestion = ({
  AiSuggestion suggestion,

  /// The value in use, from the app's own settings where it knows it.
  String current,

  /// The proposal, held to [AiSuggestionCheck.maxChange]; null when it is not
  /// shown.
  String? proposed,

  /// Why the shown numbers differ from the model's, or null.
  String? noteKey,
});

/// Checks a model's suggestion against the settings actually in use.
///
/// The server can only hold `proposed` to a share of the `current` the MODEL
/// reported, and a model can misread a schedule. So the value in use is
/// recomputed here: a suggestion whose `current` disagrees keeps its ratio,
/// and every proposal is held to [maxChange] of the real value
/// (`docs/AI_SUGGESTIONS.md`).
class AiSuggestionCheck {
  const AiSuggestionCheck({required this.bolus, required this.basal});

  final ProfileBolusState bolus;
  final ProfileBasalState basal;

  /// The most a proposal may differ from the value in use.
  static const maxChange = 0.2;

  /// How far the model's `current` may be off before it counts as a misread:
  /// rounding of an average, not a different number. A misread keeps the
  /// model's proposed CHANGE (its ratio) and applies it to the value in use.
  static const tolerance = 0.05;

  CheckedAiSuggestion check(AiSuggestion suggestion) {
    final actual = _actual(suggestion);
    final reported = _number(suggestion.current);
    final proposed = _number(suggestion.proposed);
    if (actual == null || proposed == null) {
      return _withoutNumbers(suggestion);
    }
    final misread =
        reported != null &&
        reported > 0 &&
        (reported - actual).abs() > actual * tolerance;
    final wanted = misread ? actual * proposed / reported : proposed;
    final bounded = wanted.clamp(
      actual * (1 - maxChange),
      actual * (1 + maxChange),
    );
    return (
      suggestion: suggestion,
      current: _format(actual),
      proposed: _format(bounded),
      noteKey: misread
          ? 'profile.suggestions.ai.note.mismatch'
          : bounded == wanted
          ? null
          : 'profile.suggestions.ai.note.limited',
    );
  }

  CheckedAiSuggestion _withoutNumbers(AiSuggestion suggestion) =>
      (suggestion: suggestion, current: '', proposed: null, noteKey: null);

  /// The value in use for the suggestion's setting over its block (the whole
  /// day without one), or null for a setting the app does not check or a
  /// block it does not know (never compared against the whole day instead).
  double? _actual(AiSuggestion suggestion) {
    final hours = _hours(suggestion.block);
    if (hours == null) {
      return null;
    }
    return switch (suggestion.setting) {
      'basal' =>
        hours.fold<double>(0, (sum, hour) => sum + basal.active.rates[hour]) /
            hours.length,
      'carb_ratio' => _averageOf(bolus.carbSchedule, hours),
      'correction_factor' => _averageOf(bolus.correctionSchedule, hours),
      'insulin_duration' => bolus.insulinDurationH.toDouble(),
      _ => null,
    };
  }

  double _averageOf(FactorSchedule schedule, List<int> hours) =>
      hours.fold<int>(0, (sum, hour) => sum + schedule.values[hour]) /
      hours.length;

  List<int>? _hours(String? block) {
    if (block == null) {
      return FactorSchedule.allHours;
    }
    for (final candidate in DayBlock.values) {
      if (candidate.name == block) {
        return candidate.hours;
      }
    }
    return null;
  }

  double? _number(String text) => double.tryParse(text.replaceAll(',', '.'));

  /// Two decimals for basal rates, whole numbers kept whole.
  String _format(double value) {
    final rounded = (value * 100).round() / 100;
    return rounded == rounded.roundToDouble()
        ? '${rounded.round()}'
        : '$rounded';
  }
}
