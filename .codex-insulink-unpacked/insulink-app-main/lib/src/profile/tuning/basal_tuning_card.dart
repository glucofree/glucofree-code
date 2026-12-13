import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/basal/basal_profile.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/basal_check.dart';
import 'package:insulink/src/profile/tuning/basal_suggestion.dart';
import 'package:insulink/src/profile/tuning/tuning_controls.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';
import 'package:provider/provider.dart';

/// What the stored glucose suggests the basal profile could look like.
///
/// The result is written as **its own basal profile**, sitting beside the
/// others, NOT applied. Picking it is a separate, deliberate act in the basal
/// section, exactly like switching between a weekday and a weekend profile. A
/// button that changed the running basal would be software moving someone's
/// overnight insulin on the strength of a few quiet nights.
///
/// Generated on demand: the person asking has a reason to ask. The weekly
/// check (`docs/SETTINGS_SUGGESTIONS.md`) only says THAT there is something to
/// look at; the profile is still made here, by a tap.
class BasalTuningCard extends StatefulWidget {
  const BasalTuningCard({super.key});

  @override
  State<BasalTuningCard> createState() => _BasalTuningCardState();
}

class _BasalTuningCardState extends State<BasalTuningCard> {
  /// What to say when the button produced no profile. Null while it did, because
  /// then the new profile appearing in the list above IS the answer.
  String? _nothingKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TuningControls(
          titleKey: 'profile.tuning',
          descriptionKey: 'profile.tuning.description',
          onGenerate: _generate,
        ),
        ..._nothingNote(context),
      ],
    );
  }

  /// Only spoken when nothing was created. A button that silently does nothing
  /// looks broken; one whose result appears in the list above needs no caption.
  List<Widget> _nothingNote(BuildContext context) {
    final key = _nothingKey;
    if (key == null) {
      return const [];
    }
    return [
      const SizedBox(height: 12),
      LocaleText(
        key,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }

  /// Runs the analysis and, when it found anything, saves it as a new profile.
  void _generate() {
    final basal = context.read<ProfileBasalState>();
    final check = BasalCheck(
      sources: TuningSources.of(context),
      bolus: context.read<ProfileBolusState>(),
      basal: basal,
    );
    final suggestions = check.hours();
    final changes = suggestions.where((hour) => hour.isChange).toList();
    debugPrint(
      'basal tuning: ${suggestions.length} hours of day, '
      '${changes.length} changed, schedule running since ${basal.runningSince}',
    );
    if (changes.isNotEmpty) {
      _save(basal, changes);
    }
    setState(() {
      _nothingKey = changes.isNotEmpty
          ? null
          : suggestions.isNotEmpty
          ? 'profile.tuning.no_change'
          : check.changedRecently
          ? 'profile.tuning.since_change'
          : 'profile.tuning.not_enough';
    });
  }

  /// Writes the proposal as a profile of its own, INACTIVE.
  ///
  /// Named with the window it came from and the day it was made, because a list
  /// of profiles called "Suggestion" three times over is useless.
  void _save(ProfileBasalState basal, List<HourSuggestion> changes) {
    final rates = List<double>.of(basal.active.rates);
    for (final hour in changes) {
      rates[hour.hour] = hour.suggested;
    }
    final now = DateTime.now();
    final name = Locales.string(context, 'profile.tuning.profile_name')
        .replaceFirst('#', '${TuningControls.windowDays}')
        .replaceFirst('#', '${now.day}.${now.month}.');
    basal.addInactiveProfile(
      BasalProfile(
        name: name,
        rates: rates,
        // No peaks. They are an input to the editor's curve GENERATOR, not a
        // description of these rates, and the ones on the profile this was
        // measured against describe a different day. Carrying them over would
        // attach a shape to hours that came from measurement. The editor does not
        // regenerate on open, so the measured rates stand; asking it to generate
        // there is asking for a curve INSTEAD of the measurement, and gets an
        // obviously flat one rather than a plausible-looking wrong one.
        peaks: const [],
        // The daily amount follows the hours rather than being held constant: a
        // profile that gave too little overnight needs more insulin, not the same
        // amount shuffled around the clock.
        dailyTotal: rates.fold<double>(0, (sum, rate) => sum + rate),
      ),
    );
  }
}
