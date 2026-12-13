// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/services.dart';

const _channel = MethodChannel('org.glucofree.cgm_app/label_ocr');

typedef NutritionLabel = ({double? carbs, String unit});

class LabelWord {
  const LabelWord(this.text, this.left, this.top, this.right, this.bottom);
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get x => (left + right) / 2;
  double get y => (top + bottom) / 2;
  double get height => bottom - top;
}

Future<NutritionLabel> readNutritionLabel(String path) async {
  final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('read', {
    'path': path,
  });
  double position(Map<Object?, Object?> word, String key) =>
      (word[key] as num).toDouble();
  return parseNutritionLabel([
    for (final word in raw ?? const [])
      LabelWord(
        word['text'] as String,
        position(word, 'left'),
        position(word, 'top'),
        position(word, 'right'),
        position(word, 'bottom'),
      ),
  ]);
}

String _clean(String text) =>
    text.toLowerCase().trim().replaceAll(RegExp(r'^[(:]+|[):]+$'), '');

bool _sameRow(LabelWord a, LabelWord b) =>
    (a.y - b.y).abs() <= math.max(a.height, b.height) * 0.6;

NutritionLabel parseNutritionLabel(List<LabelWord> words) {
  final labels = words
      .where(
        (word) => const {
          'carboidrati',
          'carboidrato',
          'carbohydrate',
          'carbohydrates',
          'carbs',
        }.contains(_clean(word.text)),
      )
      .toList();
  if (labels.length != 1) return (carbs: null, unit: 'g');
  final label = labels.single;
  final header = <({String unit, double x})>[];
  for (final word in words.where((word) => word.y < label.y - label.height)) {
    final token = _clean(word.text);
    final together = RegExp(r'^100(g|ml)$').firstMatch(token);
    if (together != null) {
      header.add((unit: together.group(1)!, x: word.x));
    } else if (token == '100') {
      final unit = words
          .where(
            (other) =>
                _sameRow(word, other) &&
                other.left >= word.right &&
                other.left - word.right <= word.height * 1.4 &&
                const ['g', 'ml'].contains(_clean(other.text)),
          )
          .firstOrNull;
      if (unit != null) {
        header.add((unit: _clean(unit.text), x: (word.left + unit.right) / 2));
      }
    }
  }
  if (header.length != 1) return (carbs: null, unit: 'g');
  final basis = header.single;
  final amounts = <({double value, double x})>[];
  final cells =
      words
          .where((word) => _sameRow(word, label) && word.left >= label.right)
          .toList()
        ..sort((a, b) => a.left.compareTo(b.left));
  for (var index = 0; index < cells.length; index++) {
    final cell = cells[index];
    final text = _clean(cell.text);
    final match = RegExp(r'^(\d{1,3}(?:[.,]\d{1,2})?)\s*(g)?$')
        .firstMatch(text);
    if (match == null) continue;
    // A standalone "<" indicates an upper bound, not an exact value.
    if (index > 0 &&
        _clean(cells[index - 1].text) == '<' &&
        cell.left - cells[index - 1].right <= cell.height) {
      continue;
    }
    final value = double.parse(match.group(1)!.replaceAll(',', '.'));
    if (value > (basis.unit == 'ml' ? 200 : 100)) continue;
    amounts.add((value: value, x: cell.x));
  }
  amounts.sort(
    (a, b) => (a.x - basis.x).abs().compareTo((b.x - basis.x).abs()),
  );
  if (amounts.isEmpty) return (carbs: null, unit: basis.unit);
  final distance = (amounts.first.x - basis.x).abs();
  if (distance > label.height * 3 ||
      (amounts.length > 1 &&
          (amounts[1].x - basis.x).abs() - distance < label.height * 0.65)) {
    return (carbs: null, unit: basis.unit);
  }
  return (carbs: amounts.first.value, unit: basis.unit);
}
