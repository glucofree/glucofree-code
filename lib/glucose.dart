// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

class GlucoseReading {
  const GlucoseReading(this.timestamp, this.mgDl, {this.trend, this.model});

  final DateTime timestamp;
  final int mgDl;
  final String? trend;
  final String? model;

  String display(GlucoseUnit unit) => switch (mgDl) {
    39 => '<${unit.format(40)}',
    401 => '>${unit.format(400)}',
    _ => unit.format(mgDl),
  };
}

abstract interface class GlucoseSource {
  String get name;
  bool get isSimulated;
  List<GlucoseReading> get history;
}

class DemoGlucoseSource implements GlucoseSource {
  DemoGlucoseSource(DateTime now)
    : history = List.unmodifiable(
        List.generate(289, (index) {
          final value =
              128 +
              25 * math.sin(index / 11) +
              17 * math.cos(index / 5.7) +
              4 * math.sin(index * 1.6);
          return GlucoseReading(
            now.subtract(Duration(minutes: (288 - index) * 5)),
            value.round(),
          );
        }),
      );

  @override
  String get name => 'Sensore virtuale';

  @override
  bool get isSimulated => true;

  @override
  final List<GlucoseReading> history;
}

class UnavailableGlucoseSource implements GlucoseSource {
  const UnavailableGlucoseSource();

  @override
  List<GlucoseReading> get history => const [];
  @override
  bool get isSimulated => false;
  @override
  String get name => 'Nessun servizio collegato';
}

enum GlucoseUnit {
  mgDl('mg/dL'),
  mmolL('mmol/L');

  const GlucoseUnit(this.label);
  final String label;

  String format(int mgDl) => switch (this) {
    GlucoseUnit.mgDl => '$mgDl',
    GlucoseUnit.mmolL =>
      (mgDl / 18.0182).toStringAsFixed(1).replaceAll('.', ','),
  };
}

enum DemoAlert {
  started('Sensore collegato', 'Prima lettura simulata disponibile.'),
  urgentLow(
    'Glucosio molto basso',
    'Lettura simulata sotto la soglia urgente.',
  ),
  low('Glucosio basso', 'Lettura simulata sotto la soglia inferiore.'),
  high('Glucosio alto', 'Lettura simulata sopra la soglia superiore.'),
  signal('Segnale assente', 'Il sensore virtuale non invia letture.'),
  sensor('Fine sessione', 'La sessione del sensore virtuale è terminata.'),
  stopped('Sensore disconnesso', 'Il collegamento simulato si è interrotto.');

  const DemoAlert(this.label, this.message);
  final String label;
  final String message;
}
