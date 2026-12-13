import 'package:flutter/material.dart';
import 'package:insulink/src/analysis/weekly/weekly_summary_day.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/profile/profile_segments.dart';

/// Picks the weekday the weekly summary arrives on, one segment per day.
class WeeklySummaryDayPicker extends StatefulWidget {
  const WeeklySummaryDayPicker({super.key});

  @override
  State<WeeklySummaryDayPicker> createState() => _WeeklySummaryDayPickerState();
}

class _WeeklySummaryDayPickerState extends State<WeeklySummaryDayPicker> {
  static const _dayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  int? _weekday;

  @override
  void initState() {
    super.initState();
    const WeeklySummaryDay().load().then((weekday) {
      if (mounted) {
        setState(() => _weekday = weekday);
      }
    });
  }

  void _pick(int weekday) {
    setState(() => _weekday = weekday);
    const WeeklySummaryDay().save(weekday);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocaleText(
          'profile.weekly_summary.day._',
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        ProfileSegments([
          for (var index = 0; index < _dayKeys.length; index++)
            (
              labelKey: 'profile.weekly_summary.day.${_dayKeys[index]}',
              selected: _weekday == index + DateTime.monday,
              fill: null,
              onTap: () => _pick(index + DateTime.monday),
            ),
        ]),
      ],
    );
  }
}
