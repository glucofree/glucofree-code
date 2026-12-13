import 'package:flutter/material.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_adopter.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_editor.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_reply.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_values.dart';
import 'package:insulink/src/profile/tuning/day_block.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

/// One AI suggestion: what it is about, the change as a large before and
/// after, the model's reason in small print, and the actions. Hourly profiles
/// are adopted whole from their preview (`AiProfilePreview`), the insulin
/// duration right here; every setting with an editor can also be opened.
class AiSuggestionTile extends StatefulWidget {
  const AiSuggestionTile({super.key, required this.checked});

  final CheckedAiSuggestion checked;

  @override
  State<AiSuggestionTile> createState() => _AiSuggestionTileState();
}

class _AiSuggestionTileState extends State<AiSuggestionTile> {
  bool _adopted = false;

  AiSuggestion get _suggestion => widget.checked.suggestion;

  Future<void> _adopt() async {
    await _adopter(context).adopt(widget.checked);
    if (mounted) {
      setState(() => _adopted = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(scheme),
          if (widget.checked.current.isNotEmpty)
            AiSuggestionValues(checked: widget.checked),
          if (widget.checked.noteKey case final note?)
            LocaleText(
              note,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          const SizedBox(height: 6),
          Text(
            _suggestion.reason,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: scheme.onSurfaceVariant,
            ),
          ),
          _actions(context),
        ],
      ),
    );
  }

  Widget _title(ColorScheme scheme) {
    final block = _suggestion.block;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        LocaleText(
          'profile.suggestions.ai.setting.${_known(_suggestion.setting)}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        if (block != null && _isPeriod(block))
          LocaleText(
            'profile.tuning.period.$block',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final editor = AiSuggestionEditor(_suggestion.setting);
    final adoptable =
        !AiSuggestionAdopter.hourly.contains(_suggestion.setting) &&
        _adopter(context).canAdopt(widget.checked);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        children: [
          if (editor.isEditable)
            TextButton(
              onPressed: () => editor.open(context),
              child: const LocaleText('profile.suggestions.ai.open_editor'),
            ),
          if (adoptable) _adoptButton(),
        ],
      ),
    );
  }

  Widget _adoptButton() {
    if (_adopted) {
      return FilledButton.icon(
        onPressed: null,
        icon: const Icon(PhosphorIconsBold.check, size: 16),
        label: const LocaleText('profile.suggestions.ai.adopted'),
      );
    }
    return FilledButton(
      onPressed: _adopt,
      child: const LocaleText('profile.suggestions.ai.adopt'),
    );
  }

  AiSuggestionAdopter _adopter(BuildContext context) => AiSuggestionAdopter(
    bolus: context.read<ProfileBolusState>(),
    basal: context.read<ProfileBasalState>(),
  );

  bool _isPeriod(String block) =>
      DayBlock.values.any((period) => period.name == block);

  String _known(String setting) =>
      AiSuggestionEditor.editable.contains(setting) ||
          AiSuggestionAdopter.adoptable.contains(setting)
      ? setting
      : 'other';
}
