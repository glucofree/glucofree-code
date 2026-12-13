// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'glucose.dart';

class MonitorNotifications {
  static const channel = MethodChannel('org.glucofree.cgm_app/notifications');

  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> vibrate() => channel.invokeMethod<void>('vibrate');

  static Future<void> openVibrationChannel() =>
      channel.invokeMethod<void>('openVibrationChannel');

  static Future<void> openAlarmVolume() =>
      channel.invokeMethod<void>('openAlarmVolume');

  static Future<void> stopPreview() =>
      channel.invokeMethod<void>('stopPreview');

  static Future<void> previewFile(String uri, double volume) =>
      channel.invokeMethod<void>('previewFile', {'uri': uri, 'volume': volume});

  static Future<Map<String, String>?> pickSound() =>
      channel.invokeMapMethod<String, String>('pickSound');

  static Future<bool> requestPermission() async =>
      await channel.invokeMethod<bool>('requestPermission') ?? false;

  static Future<bool> takeOverview() async =>
      await channel.invokeMethod<bool>('takeOverview') ?? false;

  static Future<void> notify(
    DemoAlert type, {
    required String body,
    required String? tone,
    required String? file,
    required bool vibrate,
    bool simulation = false,
    bool vibrationTest = false,
  }) => channel.invokeMethod<void>('notify', {
    'type': type.name,
    'title': type.label,
    'body': body,
    'tone': tone,
    'file': file,
    'vibrate': vibrate,
    'simulation': simulation,
    if (vibrationTest) 'vibrationTest': true,
  });

  static Future<void> updateStatus(
    String status,
    GlucoseReading? latest,
    GlucoseUnit unit,
    List<GlucoseReading> history,
  ) => channel.invokeMethod<void>('status', {
    'status': status,
    'unit': unit.name,
    if (latest != null) ...{
      'reading': '${unit.format(latest.mgDl)} ${unit.label}',
      ..._statusReading(latest, history),
    },
  });

  static Future<bool> updateCloudStatus(
    GlucoseReading? latest,
    GlucoseUnit unit,
    List<GlucoseReading> history, {
    required bool sandbox,
    required Uri origin,
    required DateTime? checkedAt,
  }) async =>
      await channel.invokeMethod<bool>('cloudStatus', {
        'sandbox': sandbox,
        'origin': origin.origin,
        'unit': unit.name,
        if (checkedAt != null) 'checkedAt': checkedAt.millisecondsSinceEpoch,
        if (latest != null) ...{
          'reading': '${latest.display(unit)} ${unit.label}',
          ..._statusReading(latest, history),
        },
      }) ??
      false;

  static Map<String, Object> _statusReading(
    GlucoseReading latest,
    List<GlucoseReading> history,
  ) {
    final end = latest.timestamp;
    final start = end.subtract(const Duration(hours: 3));
    final points = [
      for (final reading in history)
        if (!reading.timestamp.isBefore(start) &&
            !reading.timestamp.isAfter(end))
          [reading.timestamp.difference(start).inMilliseconds, reading.mgDl],
    ];
    return {'time': end.millisecondsSinceEpoch, 'points': points};
  }

  static Future<void> stopStatus() => channel.invokeMethod<void>('stopStatus');
  static Future<void> stopCloudStatus() =>
      channel.invokeMethod<void>('stopCloudStatus');
}

/// Resolves real sensor transitions. Cloud history never supplies events here.
class SensorAlertTracker {
  static const urgentLowMgDl = 50;
  SensorAlertTracker({this._lastReading});

  DateTime? _lastReading;
  DateTime? get lastReading => _lastReading;
  bool _hadReading = false;
  bool _ended = false;
  bool _signalLost = false;
  DemoAlert? _glucose;

  List<DemoAlert> update({
    required bool hasSession,
    required bool sessionEnded,
    required GlucoseReading? current,
    required int low,
    required int high,
  }) {
    final alerts = <DemoAlert>[];
    if (!hasSession) {
      if (_hadReading && !_ended) alerts.add(DemoAlert.stopped);
      _hadReading = _ended = _signalLost = false;
      _glucose = null;
      return alerts;
    }
    if (sessionEnded) {
      if (!_ended) alerts.add(DemoAlert.sensor);
      _ended = true;
      return alerts;
    }
    if (current == null) {
      if (_hadReading && !_signalLost) alerts.add(DemoAlert.signal);
      _signalLost = _hadReading;
      return alerts;
    }
    if (!_hadReading) alerts.add(DemoAlert.started);
    _hadReading = true;
    _signalLost = false;
    if (_lastReading?.isBefore(current.timestamp) == false) return alerts;
    _lastReading = current.timestamp;
    final glucose = current.mgDl <= urgentLowMgDl
        ? DemoAlert.urgentLow
        : current.mgDl < low
        ? DemoAlert.low
        : current.mgDl > high
        ? DemoAlert.high
        : null;
    if (glucose != null &&
        glucose != _glucose &&
        !(glucose == DemoAlert.low && _glucose == DemoAlert.urgentLow)) {
      alerts.add(glucose);
    }
    _glucose = glucose;
    return alerts;
  }
}
