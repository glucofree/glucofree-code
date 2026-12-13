import 'package:flutter/material.dart';
import 'package:insulink/src/analysis/weekly/weekly_figure_line.dart';
import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/analysis/weekly/weekly_hero.dart';
import 'package:insulink/src/analysis/weekly/weekly_lines.dart';
import 'package:insulink/src/base/empty_state.dart';
import 'package:insulink/src/base/ink_panel.dart';
import 'package:insulink/src/base/section_header.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/theme/insulink_theme.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

/// One week's figures under the pager: time in range as the lead, then glucose,
/// insulin and food, and activity, each as a key/value panel. A section the
/// phone holds nothing for is left out.
class WeeklyReview extends StatelessWidget {
  const WeeklyReview({
    super.key,
    required this.current,
    required this.previous,
  });

  final WeeklyFigures current;
  final WeeklyFigures previous;

  @override
  Widget build(BuildContext context) {
    if (current.isEmpty) {
      return const EmptyState(
        icon: PhosphorIconsBold.calendarBlank,
        titleKey: 'analysis.weekly.empty',
      );
    }
    final lines = WeeklyLines(
      context,
      current,
      previous,
      context.watch<ProfileGlucoseState>(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (current.glucose != null) WeeklyHero(lines.inRange),
        ..._section('analysis.weekly.glucose', lines.glucoseLines),
        ..._section('analysis.weekly.insulin', lines.insulinLines),
        ..._section('analysis.weekly.activity', lines.activityLines),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
          child: LocaleText(
            'analysis.weekly.compared',
            style: InkText.caption.copyWith(color: context.ink.muted),
          ),
        ),
      ],
    );
  }

  /// A header over a panel of the [lines] that hold a value; nothing when
  /// none does.
  List<Widget> _section(String titleKey, List<WeeklyFigureLine> lines) {
    final shown = [
      for (final line in lines)
        if (line.current != null) WeeklyFigureRow(line),
    ];
    if (shown.isEmpty) {
      return const [];
    }
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: SectionHeader(titleKey: titleKey),
      ),
      InkPanel.list(rows: shown),
    ];
  }
}
