import 'package:flutter/material.dart';
import 'package:insulink/src/base/circle_icon_button.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// The selected hour of a 24-bar schedule with its value between a minus and a
/// plus button. Shared by the basal editor and the bolus factor schedule
/// editor, which edit the same kind of hourly schedule.
class HourValueStepper extends StatelessWidget {
  const HourValueStepper({
    super.key,
    required this.hour,
    required this.valueText,
    required this.onLower,
    required this.onRaise,
  });

  final int hour;

  /// The hour's value as it should read, unit included.
  final String valueText;
  final VoidCallback onLower;
  final VoidCallback onRaise;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        CircleIconButton(
          icon: PhosphorIconsBold.minus,
          accent: accent,
          onTap: onLower,
        ),
        Column(
          children: [
            Text(
              '${hour.toString().padLeft(2, '0')}:00',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ],
        ),
        CircleIconButton(
          icon: PhosphorIconsBold.plus,
          accent: accent,
          onTap: onRaise,
        ),
      ],
    );
  }
}
