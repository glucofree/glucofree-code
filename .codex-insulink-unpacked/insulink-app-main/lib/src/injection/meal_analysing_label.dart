import 'package:flutter/material.dart';
import 'package:insulink/src/injection/meal_analysis_progress.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/theme/insulink_theme.dart';

/// The wait above the deck while the photos are analysed, in the slot the
/// zoom takes in the live picture: one line saying what happens, over a thin
/// bar that fills as it goes ([MealAnalysisProgress]). First the upload with
/// its percentage, then the server's step with the seconds it still expects,
/// "almost done" once those run out. A new step fades in over the old one.
///
/// It sits on the zoom's dark pill, in full white: the photo can reach behind
/// the foot, and a bright plate there swallowed the dimmed type.
class MealAnalysingLabel extends StatelessWidget {
  const MealAnalysingLabel({super.key, required this.progress});

  final MealAnalysisProgress progress;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(InkRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
        child: ListenableBuilder(
          listenable: progress,
          builder: (context, _) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [_line(), _bar(context)],
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress.fraction),
        duration: const Duration(milliseconds: 250),
        builder: (context, value, _) => LinearProgressIndicator(
          value: value,
          minHeight: 3,
          borderRadius: BorderRadius.circular(2),
          color: context.ink.accent,
          backgroundColor: Colors.white24,
        ),
      ),
    );
  }

  /// One line: a long food name or search query is cut, the foot must not
  /// grow while the user decides.
  Widget _line() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _what(),
          ),
        ),
        ?_left(),
      ],
    );
  }

  Widget _what() {
    final style = InkText.label.copyWith(color: Colors.white);
    if (progress.uploading) {
      return LocaleText(
        'injection.photo.uploading',
        key: const ValueKey('uploading'),
        params: ['${(progress.uploaded * 100).round()}'],
        style: style,
      );
    }
    final step = progress.step;
    return LocaleText(
      step?.localeKey ?? 'injection.photo.analysing',
      key: ValueKey('${step?.step}${step?.detail}'),
      params: [step?.detail ?? ''],
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  /// " · about 8 s left", or " · almost done" once overdue; nothing while
  /// the server has not said how long it expects.
  Widget? _left() {
    final seconds = progress.remainingSeconds;
    if (seconds == null) {
      return null;
    }
    return LocaleText(
      seconds == 0 ? 'injection.photo.almost' : 'injection.photo.remaining',
      params: ['$seconds'],
      style: InkText.label.copyWith(color: Colors.white70),
    );
  }
}
