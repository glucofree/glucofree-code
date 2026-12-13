import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/meal_clip.dart';

void main() {
  test('frames sit in the middle of equal slices of the clip', () {
    expect(const ClipFrameTimes(5000).times, [500, 1500, 2500, 3500, 4500]);
    expect(const ClipFrameTimes(1000, count: 2).times, [250, 750]);
  });
}
