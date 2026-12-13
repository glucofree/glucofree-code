import 'package:flutter/material.dart';
import 'package:insulink/src/analysis/weekly/weekly_stats_page.dart';
import 'package:insulink/src/base/header_icon_button.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// Opens the weekly review, from beside the analysis title.
class WeeklyStatsButton extends StatelessWidget {
  const WeeklyStatsButton({super.key});

  @override
  Widget build(BuildContext context) {
    return HeaderIconButton(
      icon: PhosphorIconsRegular.calendarCheck,
      labelKey: 'analysis.weekly.open',
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const WeeklyStatsPage())),
    );
  }
}
