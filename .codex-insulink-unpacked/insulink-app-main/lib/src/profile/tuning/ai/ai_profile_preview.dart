import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_profile_bars.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_adopter.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

/// Every suggestion for one hourly profile (basal, carb ratio, correction
/// factor) as a mini 24 hour chart, today's profile behind the suggested one,
/// and one button that writes the whole profile at once.
class AiProfilePreview extends StatefulWidget {
  const AiProfilePreview({
    super.key,
    required this.setting,
    required this.suggestions,
  });

  final String setting;
  final List<CheckedAiSuggestion> suggestions;

  @override
  State<AiProfilePreview> createState() => _AiProfilePreviewState();
}

class _AiProfilePreviewState extends State<AiProfilePreview> {
  bool _adopted = false;

  AiSuggestionAdopter get _adopter => AiSuggestionAdopter(
    bolus: context.read<ProfileBolusState>(),
    basal: context.read<ProfileBasalState>(),
  );

  Future<void> _adopt() async {
    await _adopter.adoptAll(widget.suggestions);
    if (mounted) {
      setState(() => _adopted = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final adopter = _adopter;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LocaleText(
            'profile.suggestions.ai.setting.${widget.setting}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          AiProfileBars(
            before: adopter.hourlyNow(widget.setting),
            after: adopter.hourlyAfter(widget.setting, widget.suggestions),
          ),
          Align(alignment: Alignment.centerRight, child: _button()),
        ],
      ),
    );
  }

  Widget _button() {
    if (_adopted) {
      return FilledButton.icon(
        onPressed: null,
        icon: const Icon(PhosphorIconsBold.check, size: 16),
        label: const LocaleText('profile.suggestions.ai.adopted'),
      );
    }
    return FilledButton(
      onPressed: _adopt,
      child: const LocaleText('profile.suggestions.ai.adopt_profile'),
    );
  }
}
