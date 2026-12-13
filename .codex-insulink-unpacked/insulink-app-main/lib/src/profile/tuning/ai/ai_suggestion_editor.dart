import 'package:flutter/material.dart';
import 'package:insulink/src/profile/basal/basal_editor.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_editor.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_selection.dart';
import 'package:insulink/src/profile/profile_topic_page.dart';
import 'package:provider/provider.dart';

/// The editor an AI suggestion is about, so the user can make the change
/// themselves. The suggestion is never written into it: the editor opens on
/// the values in use.
class AiSuggestionEditor {
  const AiSuggestionEditor(this.setting);

  /// The contract's setting name.
  final String setting;

  /// Settings with an editor to open; `other` has none.
  static const editable = {
    'basal',
    'carb_ratio',
    'correction_factor',
    'target',
  };

  bool get isEditable => editable.contains(setting);

  void open(BuildContext context) {
    final page = _page(context);
    if (page != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }
  }

  Widget? _page(BuildContext context) => switch (setting) {
    'basal' => BasalEditor(
      index: context.read<ProfileBasalState>().activeIndex,
    ),
    'carb_ratio' => _factorEditor(context, FactorScheduleSetting.carb),
    'correction_factor' => _factorEditor(
      context,
      FactorScheduleSetting.correction,
    ),
    'target' => const ProfileTopicPage(
      titleKey: 'profile.glucose',
      children: [ProfileGlucoseSelection()],
    ),
    _ => null,
  };

  Widget _factorEditor(BuildContext context, FactorScheduleSetting factor) {
    final bolus = context.read<ProfileBolusState>();
    final isCarb = identical(factor, FactorScheduleSetting.carb);
    return FactorScheduleEditor(
      labelKey: isCarb ? 'profile.bolus.carb' : 'profile.bolus.correction',
      valueKey: isCarb
          ? 'profile.bolus.carb.value'
          : 'profile.bolus.correction.value',
      setting: factor,
      schedule: isCarb ? bolus.carbSchedule : bolus.correctionSchedule,
      onSave: isCarb ? bolus.setCarbSchedule : bolus.setCorrectionSchedule,
    );
  }
}
