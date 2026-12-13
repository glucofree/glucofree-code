import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/meal_analysis_progress.dart';
import 'package:insulink/src/injection/photo_estimate_step.dart';

/// The bar must move through the upload first, then follow the server's
/// expected duration without ever filling before the answer, and each food
/// the model names shows once.
void main() {
  test('the upload fills the first share of the bar', () {
    final progress = MealAnalysisProgress()..onUploaded(0.5);
    expect(
      progress.fraction,
      closeTo(MealAnalysisProgress.uploadShare / 2, 1e-9),
    );
    expect(progress.remainingSeconds, isNull);
  });

  test('the analysis follows the expected duration', () {
    final progress = MealAnalysisProgress()
      ..onUploaded(1)
      ..receive(
        const PhotoEstimateStep(
          step: 'looking',
          detail: '',
          elapsedMs: 5000,
          expectedMs: 10000,
        ),
      );
    expect(progress.fraction, closeTo(0.575, 0.02));
    expect(progress.remainingSeconds, 5);
  });

  test('an overdue run stops short of a full bar', () {
    final progress = MealAnalysisProgress()
      ..onUploaded(1)
      ..receive(
        const PhotoEstimateStep(
          step: 'looking',
          detail: '',
          elapsedMs: 30000,
          expectedMs: 10000,
        ),
      );
    expect(progress.fraction, lessThan(1));
    expect(progress.remainingSeconds, 0);
  });

  test('each food the model names shows once, in order', () {
    final progress = MealAnalysisProgress();
    for (final food in ['Toast', 'Butter', 'Toast']) {
      progress.receive(PhotoEstimateStep(step: 'estimating', detail: food));
    }
    progress.receive(
      const PhotoEstimateStep(step: 'searching', detail: 'Nutella'),
    );
    expect(progress.foods, ['Toast', 'Butter']);
  });
}
