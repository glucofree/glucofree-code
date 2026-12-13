import 'package:flutter/widgets.dart';
import 'package:insulink/src/request/request.dart';
import 'package:insulink/src/request/response_json.dart';

/// Where the server's estimate of a meal photo is while it runs (`insulink-api`
/// `docs/MEAL_PHOTO_ESTIMATE.md`, Progress): looking at the photo, searching
/// the web for a product (the query as [detail]) or looking at one food (its
/// name as [detail]). Shown under "Analysing", so a long run visibly moves.
/// [elapsedMs] and [expectedMs] say how long the run has taken and is expected
/// to take, for the progress bar; null from a server that does not send them.
class PhotoEstimateStep {
  const PhotoEstimateStep({
    required this.step,
    required this.detail,
    this.elapsedMs,
    this.expectedMs,
  });

  /// The steps this app has words for; a newer server's other steps show none.
  static const _known = {'looking', 'searching', 'estimating'};

  final String step;
  final String detail;
  final int? elapsedMs;
  final int? expectedMs;

  /// The step the user's running estimate is at. Null when none runs, the
  /// request failed, or the step is unknown.
  static Future<PhotoEstimateStep?> request(BuildContext context) async {
    final response = await Request.get(
      url: '/nutrition/estimate/progress/',
    ).send(context);
    final json = response?.jsonObject;
    final step = json?['step'];
    if (json == null || !response!.isApiSuccess || !_known.contains(step)) {
      return null;
    }
    return PhotoEstimateStep(
      step: step as String,
      detail: json['detail'] as String? ?? '',
      elapsedMs: (json['elapsed_ms'] as num?)?.toInt(),
      expectedMs: (json['expected_ms'] as num?)?.toInt(),
    );
  }

  String get localeKey => 'injection.photo.step.$step';
}
