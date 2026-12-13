// SPDX-License-Identifier: GPL-3.0-only

part of 'care_report_page.dart';

const _hourTicks = [0, 4, 8, 12, 16, 20, 23];
const _hourMethod =
    'Ogni punto riassume le letture di quell’ora nei 90 giorni. '
    'I giorni con letture contribuiscono in egual misura.';

class _HourScale {
  _HourScale(List<CareHourAverage> averages) {
    final values = averages.map((hour) => hour.mean).nonNulls;
    final min = values.reduce(math.min);
    final max = values.reduce(math.max);
    low = math.max(0, ((min - 5) / 10).floor() * 10);
    final top = ((max + 5) / 10).ceil() * 10;
    high = low + math.max(20, ((top - low) / 20).ceil() * 20);
  }

  late final int low;
  late final int high;
  int get middle => (low + high) ~/ 2;
  List<int> get ticks => [low, middle, high];
  double fraction(int reading) => (reading - low) / (high - low);
}

class _HourlyProfile extends StatelessWidget {
  const _HourlyProfile({required this.averages, required this.unit});

  final List<CareHourAverage> averages;
  final GlucoseUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasData = averages.any((hour) => hour.mean != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Glicemia media per ora', style: theme.textTheme.titleLarge),
        const SizedBox(height: 7),
        const Text(_hourMethod),
        const SizedBox(height: 12),
        if (hasData) ...[
          Text(unit.label, style: theme.textTheme.labelMedium),
          const SizedBox(height: 6),
          Semantics(
            container: true,
            label: 'Grafico interattivo delle medie orarie.',
            explicitChildNodes: true,
            child: _HourlyPointChart(averages: averages, unit: unit),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Valori orari e giorni con letture'),
            children: [
              for (final (hour, average) in averages.indexed)
                ListTile(
                  dense: true,
                  title: Text('${_two(hour)}:00'),
                  subtitle: Text(
                    average.mean == null
                        ? 'Nessuna lettura'
                        : '${unit.format(average.mean!)} ${unit.label} · '
                              '${average.days} ${average.days == 1 ? 'giorno' : 'giorni'}',
                  ),
                ),
            ],
          ),
        ] else
          const Text('Servono letture del sensore per mostrare il grafico.'),
      ],
    );
  }
}

String _hourAverageLabel(int hour, CareHourAverage data, GlucoseUnit unit) =>
    '${_two(hour)}:00 · ${unit.format(data.mean!)} ${unit.label}';

String _hourDays(CareHourAverage data) =>
    '${data.days} ${data.days == 1 ? 'giorno con letture' : 'giorni con letture'}';

class _HourPlot {
  _HourPlot(Size size, double reservedTop, List<CareHourAverage> averages)
    : bounds = Rect.fromLTRB(
        40,
        reservedTop,
        size.width - 15,
        size.height - 25,
      ),
      scale = _HourScale(averages);

  final Rect bounds;
  final _HourScale scale;

  double x(int hour) => bounds.left + bounds.width * hour / 23;
  double y(int value) => bounds.bottom - bounds.height * scale.fraction(value);
  Offset point(int hour, int mean) => Offset(x(hour), y(mean));

  int? hit(Offset touch, List<CareHourAverage> averages) {
    var bestDistance = 28.0 * 28;
    int? nearest;
    for (final (hour, sample) in averages.indexed) {
      final mean = sample.mean;
      if (mean == null) continue;
      final distance = (point(hour, mean) - touch).distanceSquared;
      if (distance <= bestDistance) {
        bestDistance = distance;
        nearest = hour;
      }
    }
    return nearest;
  }
}

class _HourlyPointChart extends StatefulWidget {
  const _HourlyPointChart({required this.averages, required this.unit});

  final List<CareHourAverage> averages;
  final GlucoseUnit unit;

  @override
  State<_HourlyPointChart> createState() => _HourlyPointChartState();
}

class _HourlyPointChartState extends State<_HourlyPointChart> {
  int? _selected;

  @override
  void didUpdateWidget(covariant _HourlyPointChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.averages != oldWidget.averages) _selected = null;
  }

  void _select(int? hour) => setState(() {
    _selected = hour == _selected ? null : hour;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reservedTop = MediaQuery.textScalerOf(context).scale(24) + 32;
    final selected = _selected;
    final sample = selected == null ? null : widget.averages[selected];
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, 162 + reservedTop);
        final plot = _HourPlot(size, reservedTop, widget.averages);
        final point = sample == null
            ? null
            : plot.point(selected!, sample.mean!);
        return GestureDetector(
          key: const ValueKey('hourly-report-chart'),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: (details) =>
              _select(plot.hit(details.localPosition, widget.averages)),
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: size,
                  painter: _HourlyPainter(
                    widget.averages,
                    widget.unit,
                    theme.colorScheme,
                    plot,
                    selected,
                    _select,
                  ),
                ),
                if (point == null)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Text(
                      'Tocca un punto per vedere la media.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: size.height - point.dy + 10,
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment(2 * point.dx / size.width - 1, 0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Semantics(
                              liveRegion: true,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _hourAverageLabel(
                                      selected!,
                                      sample!,
                                      widget.unit,
                                    ),
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  Text(
                                    _hourDays(sample),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HourlyPainter extends CustomPainter {
  const _HourlyPainter(
    this.averages,
    this.unit,
    this.colors,
    this.plot,
    this.selected,
    this.onSelect,
  );

  final List<CareHourAverage> averages;
  final GlucoseUnit unit;
  final ColorScheme colors;
  final _HourPlot plot;
  final int? selected;
  final ValueChanged<int?> onSelect;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 120) return;
    final bounds = plot.bounds;
    final text = TextPainter(textDirection: TextDirection.ltr);
    void label(String value, double dx, double dy, double alignment) {
      text
        ..text = TextSpan(
          text: value,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10),
        )
        ..layout();
      text.paint(canvas, Offset(dx - text.width * alignment, dy));
    }

    final grid = Paint()..color = colors.outlineVariant;
    for (final value in plot.scale.ticks) {
      final y = plot.y(value);
      canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), grid);
      label(unit.format(value), bounds.left - 7, y - 6, 1);
    }
    for (final hour in _hourTicks) {
      label(_two(hour), plot.x(hour), bounds.bottom + 7, .5);
    }
    text.dispose();

    final line = Paint()
      ..color = colors.primary
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    Offset? preceding;
    for (final (hour, average) in averages.indexed) {
      final mean = average.mean;
      if (mean == null) {
        preceding = null;
        continue;
      }
      final point = plot.point(hour, mean);
      if (preceding != null) canvas.drawLine(preceding, point, line);
      canvas.drawCircle(point, 3.2, line);
      preceding = point;
    }
    final hour = selected;
    if (hour != null) {
      final point = plot.point(hour, averages[hour].mean!);
      canvas.drawCircle(
        point,
        7,
        Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final (hour, average) in averages.indexed)
          if (average.mean case final mean?)
            CustomPainterSemantics(
              rect: Rect.fromCenter(
                center: plot.point(hour, mean),
                width: 24,
                height: 24,
              ),
              properties: SemanticsProperties(
                label:
                    '${_hourAverageLabel(hour, average, unit)} · ${_hourDays(average)}',
                textDirection: TextDirection.ltr,
                button: true,
                selected: selected == hour,
                onTap: () => onSelect(hour),
              ),
            ),
      ];

  @override
  bool shouldRepaint(_HourlyPainter oldDelegate) =>
      averages != oldDelegate.averages ||
      unit != oldDelegate.unit ||
      colors != oldDelegate.colors ||
      plot.bounds != oldDelegate.plot.bounds ||
      selected != oldDelegate.selected;
}

pw.Widget _pdfHourlyChart(
  List<CareHourAverage> averages,
  GlucoseUnit unit,
  pw.Font font,
  pw.Context context,
) {
  final scale = _HourScale(averages);
  final axisFont = font.getFont(context);
  const height = 100.0;
  return pw.CustomPaint(
    size: const PdfPoint(520, height),
    painter: (canvas, size) {
      const left = 28.0;
      const bottom = 17.0;
      final right = size.x - 12;
      double x(int hour) => left + (right - left) * hour / 23;
      double y(int value) =>
          bottom + (height - bottom - 8) * scale.fraction(value);
      for (final value in scale.ticks) {
        canvas
          ..setStrokeColor(PdfColors.grey300)
          ..setLineWidth(.5)
          ..drawLine(left, y(value), right, y(value))
          ..strokePath()
          ..setFillColor(PdfColors.grey700)
          ..drawString(axisFont, 8, unit.format(value), 1, y(value) - 3);
      }
      for (final hour in _hourTicks) {
        canvas.drawString(axisFont, 8, _two(hour), x(hour) - 4, 4);
      }

      PdfPoint? preceding;
      for (final (hour, average) in averages.indexed) {
        final mean = average.mean;
        if (mean == null) {
          preceding = null;
          continue;
        }
        final point = PdfPoint(x(hour), y(mean));
        if (preceding != null) {
          canvas
            ..setStrokeColor(PdfColors.teal800)
            ..setLineWidth(1.2)
            ..drawLine(preceding.x, preceding.y, point.x, point.y)
            ..strokePath();
        }
        canvas
          ..setFillColor(PdfColors.teal800)
          ..drawEllipse(point.x, point.y, 1.8, 1.8)
          ..fillPath();
        preceding = point;
      }
    },
  );
}
