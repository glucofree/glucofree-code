import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/factor_check.dart';
import 'package:insulink/src/profile/tuning/factor_suggestion_row.dart';
import 'package:insulink/src/profile/tuning/tuning_controls.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';
import 'package:provider/provider.dart';

/// What the logged doses suggest for the correction factor and the carbohydrate
/// factor, per stretch of the day, and for the insulin duration.
///
/// The bolus counterpart of `BasalTuningCard`, and it keeps that card's rule:
/// **nothing is applied by the analysis**. Each proposal is shown beside the
/// setting in use and adopted only by a deliberate tap, because a few weeks of
/// doses do not justify software changing what a bolus calculator hands
/// somebody.
class FactorTuningCard extends StatefulWidget {
  const FactorTuningCard({super.key});

  @override
  State<FactorTuningCard> createState() => _FactorTuningCardState();
}

class _FactorTuningCardState extends State<FactorTuningCard> {
  /// The changed proposals of the last run. Empty until the button is pressed,
  /// and an entry disappears as it is adopted.
  final List<FactorProposal> _found = [];

  /// Settings the run could measure nothing for, so the card can say WHICH data
  /// is missing instead of leaving the user to wonder why only one row appeared.
  final List<String> _unmeasured = [];

  /// What to say when the run produced nothing to offer.
  String? _nothingKey;

  static const _settings = ['correction', 'carb', 'duration'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TuningControls(
          titleKey: 'profile.tuning.factors',
          descriptionKey: 'profile.tuning.factors.description',
          onGenerate: _generate,
        ),
        for (final proposal in _found) ...[
          const SizedBox(height: 12),
          FactorSuggestionRow(
            labelKey: 'profile.bolus.${proposal.setting}._',
            valueKey: 'profile.bolus.${proposal.setting}.value',
            periodKey: proposal.period?.labelKey,
            suggestion: proposal.suggestion,
            onApply: () => _apply(proposal),
          ),
        ],
        for (final setting in _unmeasured)
          _note(context, 'profile.tuning.factors.missing.$setting'),
        if (_nothingKey case final key?) _note(context, key),
      ],
    );
  }

  Widget _note(BuildContext context, String key) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LocaleText(
        key,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  /// Adopts one proposal, and drops it from the list: the setting now IS that
  /// number, so an offer to change it to itself would only invite a second tap.
  ///
  /// A factor is a time-of-day schedule. The proposal is about the average over
  /// its stretch of the day (the whole day when it has none), so adopting it
  /// scales those hours rather than flattening them: the shape the user drew is
  /// kept (`FactorSchedule.scaledTo`).
  void _apply(FactorProposal proposal) {
    final bolus = context.read<ProfileBolusState>();
    final value = proposal.suggestion.suggested;
    final hours = proposal.period?.hours;
    switch (proposal.setting) {
      case 'correction':
        bolus.setCorrectionSchedule(
          FactorScheduleSetting.correction.adopted(
            bolus.correctionSchedule,
            value,
            hours: hours,
          ),
        );
      case 'carb':
        bolus.setCarbSchedule(
          FactorScheduleSetting.carb.adopted(
            bolus.carbSchedule,
            value,
            hours: hours,
          ),
        );
      case 'duration':
        bolus.setInsulinDurationH(value);
    }
    setState(() => _found.remove(proposal));
  }

  /// Runs [FactorCheck], which solves the three settings together per stretch
  /// of the day (`docs/FACTOR_TUNING.md`).
  void _generate() {
    final proposals = FactorCheck(
      sources: TuningSources.of(context),
      bolus: context.read<ProfileBolusState>(),
    ).proposals();
    final answered = {for (final proposal in proposals) proposal.setting};
    setState(() {
      _found
        ..clear()
        ..addAll(proposals.where((proposal) => proposal.suggestion.isChange));
      _unmeasured
        ..clear()
        ..addAll(_settings.where((setting) => !answered.contains(setting)));
      _nothingKey = _found.isNotEmpty || _unmeasured.isNotEmpty
          ? null
          : 'profile.tuning.factors.no_change';
    });
  }
}
