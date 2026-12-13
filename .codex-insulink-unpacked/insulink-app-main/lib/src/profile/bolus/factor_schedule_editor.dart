import 'package:flutter/material.dart';
import 'package:insulink/src/alert/alert.dart';
import 'package:insulink/src/base/action_buttons.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/basal/basal_bar_chart.dart';
import 'package:insulink/src/profile/basal/hour_value_stepper.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';
import 'package:insulink/src/theme/insulink_theme.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// Full-screen editor for one bolus factor's time-of-day schedule: the basal
/// editor's 24-bar chart (drag to paint an hour, tap to select it), the hour
/// stepper, and one action that copies the selected hour's value to the whole
/// day. Works on a local copy; nothing is stored until Save, and leaving with
/// unsaved edits asks to save or discard.
class FactorScheduleEditor extends StatefulWidget {
  const FactorScheduleEditor({
    super.key,
    required this.labelKey,
    required this.valueKey,
    required this.setting,
    required this.schedule,
    required this.onSave,
  });

  final String labelKey;

  /// How one value reads, with `#` for the number.
  final String valueKey;
  final FactorScheduleSetting setting;
  final FactorSchedule schedule;
  final ValueChanged<FactorSchedule> onSave;

  @override
  State<FactorScheduleEditor> createState() => _FactorScheduleEditorState();
}

class _FactorScheduleEditorState extends State<FactorScheduleEditor> {
  late FactorSchedule _schedule = widget.schedule;
  int _selectedHour = DateTime.now().hour;

  bool get _dirty => _schedule != widget.schedule;

  /// Sets [hour] to [value] snapped to the factor's step and held to its range.
  void _setHour(int hour, num value) {
    final setting = widget.setting;
    final onGrid = (value / setting.step).round() * setting.step;
    setState(() {
      _selectedHour = hour;
      _schedule = _schedule.withHour(
        hour,
        onGrid.clamp(setting.lowest, setting.highest),
      );
    });
  }

  void _applyToAllHours() {
    setState(() {
      _schedule = FactorSchedule.flat(_schedule.values[_selectedHour]);
    });
  }

  void _save() {
    widget.onSave(_schedule);
    Navigator.pop(context);
  }

  void _onBack() {
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    Alert(
      icon: PhosphorIconsBold.floppyDisk,
      description: 'profile.basal.unsaved',
      cancelButton: true,
      cancelButtonText: 'profile.basal.discard',
      confirmButtonText: 'profile.basal.save',
      callback: _save,
      cancelCallback: () => Navigator.pop(context),
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _onBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(PhosphorIconsBold.arrowLeft),
            onPressed: _onBack,
          ),
          title: LocaleText(widget.labelKey),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            LocaleText(
              'profile.bolus.schedule.hint',
              style: InkText.label.copyWith(color: context.ink.muted),
            ),
            const SizedBox(height: 16),
            _chart(),
            const SizedBox(height: 20),
            _stepper(),
            const SizedBox(height: 12),
            SecondaryActionButton(
              labelKey: 'profile.bolus.schedule.apply_all',
              icon: PhosphorIconsBold.copy,
              onPressed: _applyToAllHours,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: LocaleText('profile.basal.save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart() {
    return BasalBarChart(
      rates: [for (final value in _schedule.values) value.toDouble()],
      minValue: widget.setting.lowest.toDouble(),
      maxValue: widget.setting.highest.toDouble(),
      selectedHour: _selectedHour,
      onChanged: _setHour,
      onSelect: (hour) => setState(() => _selectedHour = hour),
    );
  }

  Widget _stepper() {
    final value = _schedule.values[_selectedHour];
    return HourValueStepper(
      hour: _selectedHour,
      valueText: Locales.string(context, widget.valueKey, params: ['$value']),
      onLower: () => _setHour(_selectedHour, value - widget.setting.step),
      onRaise: () => _setHour(_selectedHour, value + widget.setting.step),
    );
  }
}
