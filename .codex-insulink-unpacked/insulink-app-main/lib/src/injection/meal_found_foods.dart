import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:insulink/src/injection/meal_analysis_progress.dart';
import 'package:insulink/src/theme/insulink_theme.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// The foods the model has looked at so far, as small chips over the photo,
/// each popping in as the server names it ([MealAnalysisProgress.foods]). The
/// user sees the plate being read piece by piece, before the totals arrive.
class MealFoundFoods extends StatelessWidget {
  const MealFoundFoods({super.key, required this.progress});

  final MealAnalysisProgress progress;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (context, _) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final food in progress.foods)
            _Arrival(
              key: ValueKey(food),
              child: _FoodChip(food: food),
            ),
        ],
      ),
    );
  }
}

/// A second video frame as a small tilted card over the corner of the first,
/// so the user sees several views go to the analysis.
class MealSideViewInset extends StatelessWidget {
  const MealSideViewInset({super.key, required this.photo});

  final Uint8List photo;

  @override
  Widget build(BuildContext context) {
    return _Arrival(
      child: Transform.rotate(
        angle: 0.05,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(InkRadius.field),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(InkRadius.field - 2),
            child: Image.memory(
              photo,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

class _FoodChip extends StatelessWidget {
  const _FoodChip({required this.food});

  final String food;

  @override
  Widget build(BuildContext context) {
    final accent = context.ink.accent;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(InkRadius.field),
        border: Border.all(color: accent.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Icon(PhosphorIconsBold.check, size: 14, color: accent),
            Text(food, style: InkText.label.copyWith(color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

/// Fades and springs [child] in once, when it first appears; reduced motion
/// shows it at once.
class _Arrival extends StatelessWidget {
  const _Arrival({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: Transform.scale(scale: 0.8 + 0.2 * value, child: child),
        ),
      ),
      child: child,
    );
  }
}
