// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'glucose.dart';

const _trendChartMaxMgDl = 400;

class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.readings,
    required this.start,
    required this.duration,
    required this.unit,
    required this.low,
    required this.high,
    required this.showTarget,
    this.accent,
    this.mealTimes = const [],
  });

  final List<GlucoseReading> readings;
  final DateTime start;
  final Duration duration;
  final GlucoseUnit unit;
  final int low;
  final int high;
  final bool showTarget;
  final Color? accent;
  final List<DateTime> mealTimes;

  @override
  Widget build(BuildContext context) {
    final minimum = readings
        .map((reading) => reading.mgDl)
        .reduce((a, b) => a < b ? a : b);
    final maximum = readings
        .map((reading) => reading.mgDl)
        .reduce((a, b) => a > b ? a : b);
    return Semantics(
      image: true,
      label:
          'Grafico delle ultime ${duration.inHours} ore. '
          'Scala fino a ${unit.format(_trendChartMaxMgDl)} ${unit.label}. '
          'Minimo ${GlucoseReading(start, minimum).display(unit)}, massimo ${GlucoseReading(start, maximum).display(unit)} ${unit.label}.',
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          height: constraints.maxWidth >= 720
              ? 286
              : constraints.maxWidth >= 400
              ? 230
              : 178,
          width: double.infinity,
          child: CustomPaint(
            painter: _ChartPainter(
              this,
              Theme.of(context).colorScheme,
              MediaQuery.textScalerOf(context),
              minimum,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.chart, this.colors, this.textScaler, this.minimum);

  final TrendChart chart;
  final ColorScheme colors;
  final TextScaler textScaler;
  final int minimum;

  @override
  void paint(Canvas canvas, Size size) {
    final lowest = chart.showTarget ? math.min(minimum, chart.low) : minimum;
    final lowBound = math.min(50, (lowest / 25).floor() * 25);
    const highBound = _trendChartMaxMgDl;
    final accent = chart.accent ?? colors.primary;
    final axisStyle = TextStyle(
      color: colors.onSurfaceVariant,
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final labelPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    );
    Size measure(String label) {
      labelPainter.text = TextSpan(text: label, style: axisStyle);
      labelPainter.layout();
      return labelPainter.size;
    }

    final boundsSize = measure(chart.unit.format(highBound));
    final plot = Rect.fromLTRB(
      math.max(boundsSize.width, measure(chart.unit.format(lowBound)).width) +
          12,
      boundsSize.height / 2 + 2,
      size.width - 6,
      size.height - boundsSize.height - 10,
    );
    if (plot.isEmpty) {
      labelPainter.dispose();
      return;
    }
    double y(int value) =>
        plot.bottom - (value - lowBound) / (highBound - lowBound) * plot.height;
    double x(DateTime time) =>
        plot.left +
        time.difference(chart.start).inMilliseconds /
            chart.duration.inMilliseconds *
            plot.width;

    if (chart.showTarget) {
      final band = Rect.fromLTRB(
        plot.left,
        y(chart.high),
        plot.right,
        y(chart.low),
      );
      canvas.drawRect(band, Paint()..color = accent.withValues(alpha: .055));
    }

    final grid = Paint()..color = colors.outlineVariant.withValues(alpha: .74);
    final values = boundsSize.height * 5 + 12 <= plot.height
        ? [lowBound, 100, 200, 300, highBound]
        : [lowBound, 200, highBound];
    for (final value in values) {
      canvas.drawLine(
        Offset(plot.left, y(value)),
        Offset(plot.right, y(value)),
        grid,
      );
      final size = measure(chart.unit.format(value));
      labelPainter.paint(
        canvas,
        Offset(plot.left - size.width - 8, y(value) - size.height / 2),
      );
    }
    final tickCount = plot.width >= 205 && boundsSize.height <= 20 ? 3 : 1;
    for (var tick = 0; tick <= tickCount; tick++) {
      final fraction = tick / tickCount;
      final tickX = plot.left + plot.width * fraction;
      final minutesAgo = (chart.duration.inMinutes * (1 - fraction)).round();
      final labelSize = measure(
        minutesAgo == 0
            ? 'Ultima'
            : minutesAgo % 60 == 0
            ? '−${minutesAgo ~/ 60} h'
            : '−$minutesAgo min',
      );
      if (tick != 0 && tick != tickCount) {
        canvas.drawLine(
          Offset(tickX, plot.top),
          Offset(tickX, plot.bottom),
          grid,
        );
      }
      final alignment = tick == 0
          ? 0.0
          : tick == tickCount
          ? 1.0
          : .5;
      labelPainter.paint(
        canvas,
        Offset(tickX - labelSize.width * alignment, plot.bottom + 7),
      );
    }
    labelPainter.dispose();

    if (chart.showTarget) {
      final threshold = Paint()..color = accent.withValues(alpha: .46);
      for (final value in [chart.low, chart.high]) {
        for (var left = plot.left; left < plot.right; left += 7) {
          canvas.drawLine(
            Offset(left, y(value)),
            Offset(math.min(left + 3, plot.right), y(value)),
            threshold,
          );
        }
      }
    }

    final mealPaint = Paint()..color = colors.tertiary;
    for (final meal in chart.mealTimes) {
      final mealX = x(meal);
      if (mealX < plot.left || mealX > plot.right) continue;
      for (var top = plot.top + 6; top < plot.bottom; top += 7) {
        canvas.drawLine(
          Offset(mealX, top),
          Offset(mealX, math.min(top + 3, plot.bottom)),
          mealPaint,
        );
      }
      canvas.drawCircle(Offset(mealX, plot.top + 3), 3, mealPaint);
    }

    Offset readingPoint(GlucoseReading reading) =>
        Offset(x(reading.timestamp), y(math.min(reading.mgDl, highBound)));
    canvas.save();
    canvas.clipRect(plot.inflate(6));
    final line = Path();
    GlucoseReading? previous;
    for (final reading in chart.readings) {
      final point = readingPoint(reading);
      if (previous == null ||
          reading.timestamp.difference(previous.timestamp) >
              const Duration(minutes: 15)) {
        line.moveTo(point.dx, point.dy);
      } else {
        line.lineTo(point.dx, point.dy);
      }
      previous = reading;
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final latest = readingPoint(chart.readings.last);
    canvas.drawCircle(
      latest,
      5.2,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) =>
      oldDelegate.chart != chart ||
      oldDelegate.colors != colors ||
      oldDelegate.textScaler != textScaler;
}
