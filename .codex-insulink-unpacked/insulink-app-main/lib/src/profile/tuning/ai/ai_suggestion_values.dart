import 'package:flutter/material.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// The change at a glance: the value in use, an arrow, and the proposal in
/// large accent type, so it reads before the reason does.
class AiSuggestionValues extends StatelessWidget {
  const AiSuggestionValues({super.key, required this.checked});

  final CheckedAiSuggestion checked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final proposed = checked.proposed;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            checked.current,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (proposed != null) ...[
            const SizedBox(width: 10),
            Icon(
              PhosphorIconsBold.arrowRight,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Text(
              proposed,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: scheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
