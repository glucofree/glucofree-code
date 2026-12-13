import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../../base/ink_dialog.dart';
import '../../base/list_row.dart';
import '../../cgm/cgm_connection.dart';
import '../../cgm/cgm_controller.dart';
import '../../cgm/sensor_slot.dart';
import '../../localization/locales.dart';
import '../../profile/glucose/profile_glucose_state.dart';
import '../../profile/security/profile_security_state.dart';
import '../../theme/glucose_colors.dart';

/// One sensor held next to the primary: its type, its last value or warm-up,
/// a tap to make it the main sensor (once it has been found: a sensor not yet
/// seen has nothing to feed the history with), and its own stop button that
/// leaves every other sensor alone (`docs/MULTI_SENSOR.md`).
class SensorCompanionRow extends StatelessWidget {
  const SensorCompanionRow({
    super.key,
    required this.controller,
    required this.slot,
  });

  final CgmController controller;
  final SensorSlot slot;

  /// The disc is the sensor's identity: the same glyph the type selector uses
  /// for that sensor. Once it delivers, disc and value take the glucose zone
  /// colour, the language glucose speaks everywhere in the app; while it waits
  /// the row stays neutral, since a waiting sensor only informs
  /// (`docs/DESIGN.md`, three foreground tones).
  @override
  Widget build(BuildContext context) {
    final mgdl = controller.fleet?.latestMgdl(slot);
    final zone = mgdl == null ? null : _zoneColor(context, mgdl);
    return ListRow(
      icon: _typeIcon,
      title: Locales.string(context, _typeKey),
      subtitle: _status(context, mgdl),
      tone: zone == null ? ListRowTone.neutral : ListRowTone.accent,
      glyphColor: zone,
      subtitleColor: zone,
      onTap: slot.resolved ? () => _confirmPrimary(context) : null,
      trailing: _stopButton(context),
    );
  }

  Color _zoneColor(BuildContext context, int mgdl) => Theme.of(context)
      .extension<GlucoseColors>()!
      .forValue(mgdl, context.watch<ProfileGlucoseState>());

  IconData get _typeIcon => slot.type == SensorType.abbottLibre3
      ? PhosphorIconsBold.broadcast
      : PhosphorIconsFill.drop;

  String get _typeKey => slot.type == SensorType.abbottLibre3
      ? 'sensor.type.libre3'
      : 'sensor.type.g7';

  /// The last value, or what the sensor is waiting for, plus the takeover note.
  String _status(BuildContext context, int? mgdl) {
    final state = mgdl != null
        ? context.watch<ProfileGlucoseState>().formatWithUnit(mgdl)
        : Locales.string(context, _waitingKey);
    if (!slot.takeover) {
      return state;
    }
    return '$state, ${Locales.string(context, 'sensor.companions.takes_over')}';
  }

  String get _waitingKey => controller.fleet?.warmingUp(slot) ?? false
      ? 'sensor.companions.warming_up'
      : 'sensor.companions.waiting';

  Widget _stopButton(BuildContext context) {
    final label = Locales.string(context, 'sensor.companions.stop');
    return Semantics(
      label: label,
      button: true,
      child: IconButton(
        tooltip: label,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        icon: const Icon(PhosphorIconsBold.linkBreak),
        onPressed: () => _confirmStop(context),
      ),
    );
  }

  void _confirmPrimary(BuildContext context) {
    InkDialog(
      icon: PhosphorIconsBold.star,
      titleKey: 'sensor.companions.make_primary_title',
      messageKey: 'sensor.companions.make_primary_body',
      actionKey: 'sensor.companions.make_primary_confirm',
      cancelKey: 'alert.cancel',
      onAction: () => controller.makePrimary(slot.key),
    ).show(context);
  }

  void _confirmStop(BuildContext context) {
    InkDialog(
      icon: PhosphorIconsBold.warning,
      tone: InkDialogTone.danger,
      titleKey: 'sensor.companions.stop_title',
      messageKey: 'sensor.companions.stop_body',
      actionKey: 'sensor.control.stop_sensor_confirm',
      cancelKey: 'alert.cancel',
      onAction: () => _authThenStop(context),
    ).show(context);
  }

  /// Stopping deletes the sensor's key and history, so it asks for the same
  /// fingerprint as stopping the primary does.
  Future<void> _authThenStop(BuildContext context) async {
    final confirmed = await ProfileSecurityState().confirm(
      GuardedAction.sensor,
      Locales.string(context, 'sensor.control.forget_auth_reason'),
      allowDeviceCredential: true,
    );
    if (confirmed) {
      await controller.stopCompanion(slot.key);
    }
  }
}
