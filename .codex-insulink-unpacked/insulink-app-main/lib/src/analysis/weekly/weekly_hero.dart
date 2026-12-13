import 'package:flutter/material.dart';
import 'package:insulink/src/analysis/weekly/weekly_figure_line.dart';
import 'package:insulink/src/base/ink_panel.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/theme/insulink_theme.dart';

/// The week's time in range as the page's lead figure, large, with its change
/// against the week before: the same headline the ranges tab opens with.
class WeeklyHero extends StatelessWidget {
  const WeeklyHero(this.inRange, {super.key});

  final WeeklyFigureLine inRange;

  @override
  Widget build(BuildContext context) {
    return InkPanel(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 12,
            children: [
              Text(
                inRange.format(inRange.current!),
                style: InkText.bigValue.copyWith(fontSize: 44),
              ),
              Flexible(
                child: LocaleText(
                  'analysis.range.in_range_share',
                  style: InkText.label.copyWith(
                    fontSize: 15,
                    color: context.ink.muted,
                  ),
                ),
              ),
            ],
          ),
          ?WeeklyChange(inRange).chip(),
        ],
      ),
    );
  }
}
