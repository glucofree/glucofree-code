import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/background_estimate/estimate_message.dart';
import 'package:insulink/src/injection/photo_estimate_limit.dart';

void main() {
  const message = EstimateMessage('run1');

  test('an upload message carries its share to the run it is for', () {
    final upload = message.upload(0.5);
    expect(message.matches(upload, EstimateMessage.uploadType), isTrue);
    expect(message.matches(upload, EstimateMessage.doneType), isFalse);
    expect(
      const EstimateMessage(
        'other',
      ).matches(upload, EstimateMessage.uploadType),
      isFalse,
    );
    expect(
      message.matches('meal_estimate', EstimateMessage.uploadType),
      isFalse,
    );
    expect(message.sentOf(upload), 0.5);
  });

  test('a done message brings the estimate across', () {
    final done = message.done({
      'success': true,
      'name': 'Toast',
      'grams': 120,
      'carbs': 48,
      'items': [
        {'name': 'Toast', 'grams': 120, 'carbs': 48},
      ],
      'photo_id': 'photo',
    });
    final estimate = message.estimateOf(done)!;
    expect(estimate.carbs, 48);
    expect(estimate.items.single.name, 'Toast');
    expect(estimate.photoId, 'photo');
  });

  test('a failed run or no answer is no estimate', () {
    expect(message.estimateOf(message.done(null)), isNull);
    expect(message.estimateOf(null), isNull);
  });

  test('a usage limit is thrown with its reset, or without one', () {
    final resetsAt = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    expect(
      () => message.estimateOf(message.limited(PhotoEstimateLimit(resetsAt))),
      throwsA(
        isA<PhotoEstimateLimit>().having(
          (limit) => limit.resetsAt,
          'resetsAt',
          resetsAt,
        ),
      ),
    );
    expect(
      () => message.estimateOf(message.limited(const PhotoEstimateLimit(null))),
      throwsA(
        isA<PhotoEstimateLimit>().having(
          (limit) => limit.resetsAt,
          'resetsAt',
          isNull,
        ),
      ),
    );
  });
}
