import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A 24 hour profile in miniature: one bar per hour, today's value as a faint
/// bar behind the suggested one, which takes the accent where it differs.
/// Hours 0, 6, 12 and 18 are marked underneath.
class AiProfileBars extends StatelessWidget {
  const AiProfileBars({super.key, required this.before, required this.after});

  final List<double> before;
  final List<double> after;

  static const _height = 56.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = [...before, ...after].fold<double>(0, math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var hour = 0; hour < after.length; hour++)
                Expanded(child: _bar(scheme, hour, top)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        _hours(scheme),
      ],
    );
  }

  Widget _bar(ColorScheme scheme, int hour, double top) {
    final changed = (after[hour] - before[hour]).abs() > 0.001;
    double height(double value) => top <= 0 ? 0 : _height * value / top;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            height: height(before[hour]),
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          FractionallySizedBox(
            widthFactor: 0.55,
            child: Container(
              height: height(after[hour]),
              decoration: BoxDecoration(
                color: changed
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hours(ColorScheme scheme) {
    final style = TextStyle(fontSize: 10, color: scheme.onSurfaceVariant);
    return Row(
      children: [
        for (final label in ['0', '6', '12', '18'])
          Expanded(child: Text(label, style: style)),
      ],
    );
  }
}
