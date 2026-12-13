import 'package:flutter/material.dart';
import 'package:insulink/src/base/ink_panel.dart';
import 'package:insulink/src/profile/tuning/ai/ai_profile_preview.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_adopter.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_reply.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_client.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_tile.dart';
import 'package:provider/provider.dart';

/// The model's answer under the button: its summary and one advisory card per
/// suggestion, or the reason there is no answer.
class AiSuggestionResult extends StatelessWidget {
  const AiSuggestionResult({super.key, required this.outcome});

  final AiSuggestionOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final reply = outcome.reply;
    if (reply == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: LocaleText(
          (outcome.failure ?? AiSuggestionFailure.unavailable).messageKey,
          style: muted,
        ),
      );
    }
    final check = AiSuggestionCheck(
      bolus: context.read<ProfileBolusState>(),
      basal: context.read<ProfileBasalState>(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reply.summary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 12),
            child: Text(
              reply.summary,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ?_previews(reply, check),
        const SizedBox(height: 12),
        if (reply.suggestions.isNotEmpty)
          InkPanel.list(
            rows: [
              for (final suggestion in reply.suggestions)
                AiSuggestionTile(checked: check.check(suggestion)),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: LocaleText('profile.suggestions.ai.disclaimer', style: muted),
        ),
      ],
    );
  }

  /// One mini chart per hourly profile with an adoptable suggestion, so the
  /// whole profile can be read and taken over at once.
  Widget? _previews(AiSuggestionReply reply, AiSuggestionCheck check) {
    final checked = reply.suggestions.map(check.check).toList();
    final previews = [
      for (final setting in AiSuggestionAdopter.hourly)
        if (checked.any(
          (one) =>
              one.suggestion.setting == setting &&
              one.proposed != null &&
              one.current.isNotEmpty,
        ))
          AiProfilePreview(setting: setting, suggestions: checked),
    ];
    return previews.isEmpty ? null : InkPanel.list(rows: previews);
  }
}
