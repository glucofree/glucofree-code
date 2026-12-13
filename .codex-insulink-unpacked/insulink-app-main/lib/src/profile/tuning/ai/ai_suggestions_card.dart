import 'dart:async';

import 'package:flutter/material.dart';
import 'package:insulink/src/base/action_buttons.dart';
import 'package:insulink/src/base/ink_panel.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/profile/profile_toggle_row.dart';
import 'package:insulink/src/profile/tuning/ai/ai_consent.dart';
import 'package:insulink/src/profile/tuning/ai/ai_progress.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_client.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_request.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_result.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

/// "Ask AI": sends the settings, the per-block statistics and the
/// deterministic suggestions through the user's server to Anthropic's model and
/// shows its advisory answer (`docs/AI_SUGGESTIONS.md`). Only after the user
/// agreed to that on this phone ([AiConsent]); nothing it says is applied.
class AiSuggestionsCard extends StatefulWidget {
  const AiSuggestionsCard({
    super.key,
    this.client = const HttpAiSuggestionClient(),
  });

  final AiSuggestionClient client;

  @override
  State<AiSuggestionsCard> createState() => _AiSuggestionsCardState();
}

class _AiSuggestionsCardState extends State<AiSuggestionsCard> {
  bool _consent = false;
  Completer<void>? _running;
  AiSuggestionOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    const AiConsent().load().then((granted) {
      if (mounted) {
        setState(() => _consent = granted);
      }
    });
  }

  void _setConsent(bool granted) {
    setState(() => _consent = granted);
    const AiConsent().save(granted);
  }

  Map<String, Object> _body() => AiSuggestionRequest(
    sources: TuningSources.of(context),
    bolus: context.read<ProfileBolusState>(),
    basal: context.read<ProfileBasalState>(),
    glucose: context.read<ProfileGlucoseState>(),
    locale: Locales.lang,
  ).toJson();

  /// Asks once; a second tap while running is impossible, the button is gone.
  Future<void> _ask() async {
    final running = Completer<void>();
    setState(() {
      _running = running;
      _outcome = null;
    });
    final outcome = await widget.client.ask(
      context,
      _body(),
      abortTrigger: running.future,
    );
    if (!mounted || running.isCompleted) {
      return;
    }
    setState(() {
      _running = null;
      _outcome = outcome;
    });
  }

  void _cancel() {
    _running?.complete();
    setState(() => _running = null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkPanel(child: _controls()),
        if (_outcome case final outcome?) AiSuggestionResult(outcome: outcome),
      ],
    );
  }

  /// What is sent, the consent and the button, in the page's one panel.
  Widget _controls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocaleText(
          'profile.suggestions.ai.privacy',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        ProfileToggleRow(
          labelKey: 'profile.suggestions.ai.consent',
          value: _consent,
          onChanged: _running == null ? _setConsent : null,
        ),
        const SizedBox(height: 8),
        _action(),
      ],
    );
  }

  Widget _action() {
    if (_running != null) {
      return AiProgress(onCancel: _cancel);
    }
    return SecondaryActionButton(
      labelKey: 'profile.suggestions.ai.ask',
      icon: PhosphorIconsBold.sparkle,
      onPressed: _consent ? _ask : null,
    );
  }
}
