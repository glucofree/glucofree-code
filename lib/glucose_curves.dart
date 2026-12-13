// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'glucose.dart';

typedef CurvePoint = ({double fraction, int mgDl});

List<CurvePoint> glucoseCurve(
  Iterable<GlucoseReading> readings,
  DateTime start,
  DateTime end,
) {
  final duration = end.difference(start).inMilliseconds;
  if (duration <= 0) return const [];
  final sorted =
      readings
          .where(
            (row) =>
                !row.timestamp.isBefore(start) &&
                !row.timestamp.isAfter(end) &&
                row.mgDl >= 40 &&
                row.mgDl <= 400,
          )
          .toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  return [
    for (final row in sorted)
      (
        fraction: row.timestamp.difference(start).inMilliseconds / duration,
        mgDl: row.mgDl,
      ),
  ];
}

const curveMin = 40;
const curveMax = 400;
const curveGap = Duration(minutes: 20);

class GlucoseCurves extends StatelessWidget {
  const GlucoseCurves({
    super.key,
    required this.series,
    required this.unit,
    required this.duration,
    required this.labels,
    this.marker,
  });

  final List<({List<CurvePoint> points, Color color})> series;
  final GlucoseUnit unit;
  final Duration duration;
  final List<String> labels;
  final double? marker;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        'Curve glicemiche in ${unit.label}. Le interruzioni indicano letture mancanti.',
    child: LayoutBuilder(
      builder: (context, constraints) => CustomPaint(
        size: Size(constraints.maxWidth, 124),
        painter: _CurvesPainter(
          series: series,
          unit: unit,
          duration: duration,
          labels: labels,
          marker: marker,
          theme: Theme.of(context),
        ),
      ),
    ),
  );
}

class _CurvesPainter extends CustomPainter {
  const _CurvesPainter({
    required this.series,
    required this.unit,
    required this.duration,
    required this.labels,
    required this.marker,
    required this.theme,
  });
  final List<({List<CurvePoint> points, Color color})> series;
  final GlucoseUnit unit;
  final Duration duration;
  final List<String> labels;
  final double? marker;
  final ThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    final x0 = unit == GlucoseUnit.mmolL ? 35.0 : 30.0;
    final width = math.max(1.0, size.width - x0 - 8);
    final height = size.height - 29;
    final plot = Rect.fromLTWH(x0, 7, width, height);
    double y(int value) =>
        7 + (curveMax - value) * height / (curveMax - curveMin);
    final grid = Paint()..color = theme.colorScheme.outlineVariant;
    void text(String label, double x, double y, [double align = 0]) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      )..layout();
      painter.paint(canvas, Offset(x - painter.width * align, y));
    }

    for (final tick in [40, 160, 280, 400]) {
      canvas.drawLine(Offset(x0, y(tick)), Offset(x0 + width, y(tick)), grid);
      text(unit.format(tick), x0 - 5, y(tick) - 6, 1);
    }
    for (final (index, label) in labels.indexed) {
      final fraction = index / (labels.length - 1);
      text(label, x0 + width * fraction, plot.bottom + 5, fraction);
    }
    if (marker case final meal?) {
      final x = x0 + width * meal;
      canvas.drawLine(
        Offset(x, plot.top),
        Offset(x, plot.bottom),
        Paint()..color = theme.colorScheme.onSurfaceVariant,
      );
    }
    canvas.save();
    canvas.clipRect(plot.inflate(2));
    final limit =
        curveGap.inMilliseconds / math.max(1, duration.inMilliseconds);
    for (final line in series) {
      final ink = Paint()
        ..color = line.color
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      CurvePoint? previous;
      for (final point in line.points) {
        final next = Offset(x0 + width * point.fraction, y(point.mgDl));
        if (previous != null && point.fraction - previous.fraction <= limit) {
          canvas.drawLine(
            Offset(x0 + width * previous.fraction, y(previous.mgDl)),
            next,
            ink,
          );
        } else {
          canvas.drawCircle(next, 1.8, ink);
        }
        previous = point;
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CurvesPainter oldDelegate) =>
      oldDelegate.series != series ||
      oldDelegate.unit != unit ||
      oldDelegate.duration != duration ||
      oldDelegate.labels != labels ||
      oldDelegate.marker != marker ||
      oldDelegate.theme != theme;
}
