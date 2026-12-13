import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/basal/basal_bar_chart.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_editor.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';
import 'package:insulink/src/theme/insulink_theme.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// A tappable summary of one bolus factor's time-of-day schedule: its label,
/// the value in force now (and the span over the day when it changes) and a
/// preview of the 24 hours with the current one marked. Opens [FactorScheduleEditor] on tap.
class FactorScheduleCard extends StatelessWidget {
  const FactorScheduleCard({
    super.key,
    required this.labelKey,
    required this.valueKey,
    required this.setting,
    required this.schedule,
    required this.onSave,
  });

  final String labelKey;
  final String valueKey;
  final FactorScheduleSetting setting;
  final FactorSchedule schedule;
  final ValueChanged<FactorSchedule> onSave;

  void _openEditor(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FactorScheduleEditor(
          labelKey: labelKey,
          valueKey: valueKey,
          setting: setting,
          schedule: schedule,
          onSave: onSave,
        ),
      ),
    );
  }

  /// The value the calculator uses right now.
  String _nowText(BuildContext context, int hour) =>
      Locales.string(context, valueKey, params: ['${schedule.values[hour]}']);

  /// Under the label of a schedule that changes over the day: its span.
  String _spanText(BuildContext context) => Locales.string(
    context,
    'profile.bolus.schedule.varies',
    params: ['${schedule.lowest}', '${schedule.highest}'],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openEditor(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context, theme, hour),
              const SizedBox(height: 10),
              BasalBarChart(
                rates: [for (final value in schedule.values) value.toDouble()],
                minValue: setting.lowest.toDouble(),
                maxValue: setting.highest.toDouble(),
                selectedHour: hour,
                height: 50,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The label, and on the right the value in force now: the number a bolus
  /// would be calculated with. The now bar in the preview carries the accent,
  /// so the card answers "which value counts at the moment" at a glance.
  Widget _header(BuildContext context, ThemeData theme, int hour) {
    return Row(
      children: [
        Expanded(child: _label(context)),
        Text(
          _nowText(context, hour),
          style: InkText.row.copyWith(color: theme.colorScheme.onSurface),
        ),
        Icon(PhosphorIconsBold.caretRight, color: context.ink.muted),
      ],
    );
  }

  Widget _label(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocaleText(labelKey, style: InkText.row),
        if (!schedule.isFlat)
          Text(
            _spanText(context),
            style: InkText.caption.copyWith(color: context.ink.muted),
          ),
      ],
    );
  }
}
