import 'package:flutter/material.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestions_card.dart';

/// The settings suggestions page: only the AI review. The computed bolus and
/// basal suggestions live on their own feature pages.
class SettingsSuggestionsSection extends StatelessWidget {
  const SettingsSuggestionsSection({super.key});

  @override
  Widget build(BuildContext context) => const AiSuggestionsCard();
}
