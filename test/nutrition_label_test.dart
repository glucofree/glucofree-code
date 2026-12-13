// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/nutrition_label.dart';
import 'package:flutter_test/flutter_test.dart';

LabelWord word(String text, double x, double y, [double width = 25]) =>
    LabelWord(text, x, y, x + width, y + 14);

void main() {
  test('reads the per-100 g column and preserves decimal commas', () {
    final words = [
      word('100', 198, 10),
      word('g', 224, 10, 8),
      word('Porzione', 303, 10, 70),
      word('Carboidrati', 10, 80, 95),
      word('43,5', 199, 80),
      word('g', 226, 80, 8),
      word('13,1g', 315, 80, 38),
      word('zuccheri', 25, 102, 80),
      word('5,8g', 201, 102, 37),
    ];
    expect(parseNutritionLabel(words), (carbs: 43.5, unit: 'g'));
    expect(parseNutritionLabel(words.reversed.toList()), (
      carbs: 43.5,
      unit: 'g',
    ));
  });

  test('supports millilitres and leaves ambiguous labels blank', () {
    final liquid = [
      word('100ml', 200, 15, 47),
      word('Carbohydrate', 10, 80, 120),
      word('12.6g', 204, 80, 38),
    ];
    expect(parseNutritionLabel(liquid), (carbs: 12.6, unit: 'ml'));
    expect(parseNutritionLabel(liquid.skip(1).toList()).carbs, isNull);
    expect(
      parseNutritionLabel([...liquid, word('100g', 330, 15, 47)]).carbs,
      isNull,
    );
    expect(
      parseNutritionLabel([
        ...liquid.take(2),
        word('<', 198, 80, 7),
        word('0.5g', 206, 80, 36),
      ]).carbs,
      isNull,
    );
  });
}
