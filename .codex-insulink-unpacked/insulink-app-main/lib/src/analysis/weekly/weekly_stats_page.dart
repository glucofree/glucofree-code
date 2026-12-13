import 'package:flutter/material.dart';
import 'package:insulink/src/analysis/weekly/stats_week.dart';
import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/analysis/weekly/weekly_page_sources.dart';
import 'package:insulink/src/analysis/weekly/weekly_review.dart';
import 'package:insulink/src/base/day_pager.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/tuning/settings_suggestions_link.dart';
import 'package:insulink/src/theme/insulink_theme.dart';
import 'package:intl/intl.dart';

/// The weekly review: one calendar week (Monday to Sunday) at a time, opening
/// on the last completed one, each figure beside its change against the week
/// before. Reached from the analysis tab and from the Monday notification.
class WeeklyStatsPage extends StatefulWidget {
  const WeeklyStatsPage({super.key});

  /// How far back the pager goes: the glucose archive keeps 90 days.
  static const maxWeeksBack = 12;

  @override
  State<WeeklyStatsPage> createState() => _WeeklyStatsPageState();
}

class _WeeklyStatsPageState extends State<WeeklyStatsPage> {
  StatsWeek _week = StatsWeek.lastCompleted(DateTime.now());
  int _weeksBack = 0;

  @override
  Widget build(BuildContext context) {
    final sources = const WeeklyPageSources().watch(context);
    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        title: const LocaleText('analysis.weekly.title'),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(
          InkSpace.panelMargin,
          8,
          InkSpace.panelMargin,
          120,
        ),
        children: [
          _pager(context),
          const SizedBox(height: 12),
          WeeklyReview(
            current: WeeklyFigures(_week, sources),
            previous: WeeklyFigures(_week.previous, sources),
          ),
          const SizedBox(height: 20),
          const SettingsSuggestionsLink(),
        ],
      ),
    );
  }

  Widget _pager(BuildContext context) {
    return DayPager(
      date: _week.start,
      label: _rangeLabel(context),
      previousLabelKey: 'analysis.weekly.previous',
      nextLabelKey: 'analysis.weekly.next',
      onPrevious: _weeksBack < WeeklyStatsPage.maxWeeksBack
          ? () => _step(1)
          : null,
      onNext: _weeksBack > 0 ? () => _step(-1) : null,
    );
  }

  /// Moves [weeks] back in time; a negative count moves forward.
  void _step(int weeks) {
    setState(() {
      _weeksBack += weeks;
      _week = weeks > 0 ? _week.previous : _week.next;
    });
  }

  /// "1 Dec to 7 Dec", the Monday and the Sunday.
  String _rangeLabel(BuildContext context) {
    final format = DateFormat.MMMd(
      Localizations.localeOf(context).toLanguageTag(),
    );
    return Locales.string(
      context,
      'date.range',
      params: [format.format(_week.start), format.format(_week.lastDay)],
    );
  }
}
