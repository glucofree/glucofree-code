import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../base/ink_panel.dart';
import '../../base/list_row.dart';
import '../../base/section_header.dart';
import '../../cgm/cgm_controller.dart';
import '../../localization/locales.dart';
import '../control/sensor_pairing_form.dart';
import 'sensor_companion_row.dart';

/// The sensors held next to the main one, and the way to add another: an
/// overlapping new sensor in warm-up, or a second sensor worn alongside
/// (`docs/MULTI_SENSOR.md`). Adding opens the usual pairing form, which then
/// sets up the new sensor without touching the main one.
class SensorCompanionList extends StatelessWidget {
  const SensorCompanionList({super.key, required this.controller});

  final CgmController controller;

  @override
  Widget build(BuildContext context) {
    final companions = controller.companionSensors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: SectionHeader(titleKey: 'sensor.companions.title'),
        ),
        if (controller.adding) ...[
          SensorPairingForm(controller: controller),
          const SizedBox(height: 8),
        ],
        InkPanel.list(
          rows: [
            for (final slot in companions)
              SensorCompanionRow(controller: controller, slot: slot),
            _addRow(context),
          ],
        ),
      ],
    );
  }

  /// Opens or closes the pairing form. Dimmed while a held sensor still waits
  /// for its first scan: only one sensor may be looked for at a time.
  Widget _addRow(BuildContext context) {
    final adding = controller.adding;
    final enabled = adding || controller.canAddSensor;
    final row = ListRow(
      icon: adding ? PhosphorIconsBold.x : PhosphorIconsBold.plus,
      title: Locales.string(
        context,
        adding ? 'sensor.companions.cancel_add' : 'sensor.companions.add',
      ),
      tone: ListRowTone.neutral,
      onTap: enabled ? () => controller.setAdding(!adding) : null,
    );
    return Opacity(opacity: enabled ? 1 : 0.45, child: row);
  }
}
