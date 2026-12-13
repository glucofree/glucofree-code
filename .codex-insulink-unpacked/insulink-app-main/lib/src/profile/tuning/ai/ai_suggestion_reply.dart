/// One advisory change the model proposes. Applied only by the user's tap
/// ([AiSuggestionAdopter]): the card shows it and
/// can open the matching editor.
class AiSuggestion {
  const AiSuggestion({
    required this.setting,
    required this.block,
    required this.current,
    required this.proposed,
    required this.reason,
  });

  /// Tolerant of numbers or text for the two values: a whole number reads
  /// without a decimal, anything else as given.
  factory AiSuggestion.fromJson(Map<String, dynamic> json) {
    String text(Object? value) => switch (value) {
      null => '',
      final num number when number == number.roundToDouble() =>
        '${number.round()}',
      _ => '$value',
    };
    return AiSuggestion(
      setting: json['setting'] as String? ?? 'other',
      block: json['block'] as String?,
      current: text(json['current']),
      proposed: text(json['proposed']),
      reason: json['reason'] as String? ?? '',
    );
  }

  /// `basal`, `carb_ratio`, `correction_factor`, `target` or `other`.
  final String setting;

  /// `night`, `morning`, `midday`, `evening`, or null for the whole day.
  final String? block;
  final String current;
  final String proposed;
  final String reason;
}

/// The model's answer: a short summary and its advisory suggestions.
class AiSuggestionReply {
  const AiSuggestionReply({required this.summary, required this.suggestions});

  factory AiSuggestionReply.fromJson(Map<String, dynamic> json) =>
      AiSuggestionReply(
        summary: json['summary'] as String? ?? '',
        suggestions: [
          for (final item in json['suggestions'] as List? ?? const [])
            if (item is Map<String, dynamic>) AiSuggestion.fromJson(item),
        ],
      );

  final String summary;
  final List<AiSuggestion> suggestions;
}
