import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// What to have ready before the first activation, as short steps in a
/// tinted inset.
class PodSetupSteps extends StatelessWidget {
  const PodSetupSteps({super.key});

  static const _steps = [
    (PhosphorIconsBold.drop, 'pump.status.no_pod_steps.fill'),
    (PhosphorIconsBold.handPalm, 'pump.status.no_pod_steps.body'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (final (icon, key) in _steps) _PodSetupStepRow(icon, key),
        ],
      ),
    );
  }
}

/// One step: a small badge glyph and a single line of text.
class _PodSetupStepRow extends StatelessWidget {
  const _PodSetupStepRow(this.icon, this.textKey);

  final IconData icon;
  final String textKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: LocaleText(
              textKey,
              style: TextStyle(fontSize: 14, color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
