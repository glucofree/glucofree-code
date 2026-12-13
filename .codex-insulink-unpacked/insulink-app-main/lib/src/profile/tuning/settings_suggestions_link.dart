import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/profile_topic_page.dart';
import 'package:insulink/src/profile/tuning/settings_suggestions_section.dart';
import 'package:insulink/src/theme/brand_tints.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// A tappable panel that opens the settings suggestions with the bolus check
/// already run. Sits at the foot of the weekly review, which the one weekly
/// notification opens, so a week whose note mentioned suggestions leads
/// straight to them.
class SettingsSuggestionsLink extends StatelessWidget {
  const SettingsSuggestionsLink({super.key});

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ProfileTopicPage(
          titleKey: 'profile.suggestions',
          infoKey: 'profile.suggestions.description',
          children: [SettingsSuggestionsSection()],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tintPanel,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(PhosphorIconsBold.lightbulb, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(child: _texts(scheme)),
              Icon(PhosphorIconsBold.caretRight, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _texts(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LocaleText(
          'profile.suggestions',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        LocaleText(
          'analysis.weekly.suggestions_hint',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
