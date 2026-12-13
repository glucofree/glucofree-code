// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_aidex/cgm_aidex.dart';
import 'package:cgm_ble_flutter/cgm_ble_flutter.dart';
import 'package:cgm_core/cgm_core.dart' as cgm;
import 'package:flutter/foundation.dart';

import 'direct_sensor_connection.dart';

class AidexConnection extends DirectSensorConnection {
  AidexConnection({cgm.CgmDriver? driver, bool? supported})
    : super(
        driver:
            driver ??
            AidexSensorDriver(
              const FlutterBluePlusTransport(androidUsesFineLocation: false),
            ),
        name: 'AiDEX / LinX · Bluetooth',
        supported:
            supported ??
            (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
        matchesCode: (sensor, code) =>
            sensor.metadata['serial']?.toUpperCase() == code.toUpperCase(),
      );
}
