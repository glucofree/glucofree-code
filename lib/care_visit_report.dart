// SPDX-License-Identifier: GPL-3.0-only

part of 'care_visit_page.dart';

String _dayStamp(DateTime value) =>
    '${_two(value.day)}/${_two(value.month)}/${value.year}';

String _visitPercent(double value) =>
    '${value.toStringAsFixed(1).replaceAll('.', ',')}%';
String _reportPeriod(CareReport report) =>
    '${_dayStamp(report.start)} – ${_dayStamp(report.end)}';
String _reportSource(CareReport report) =>
    report.simulated ? '${report.source} · dati simulati' : report.source;

List<String> _visitMetrics(CareReport report, GlucoseUnit unit) => [
  if (report.possibleMinutes > 0)
    'Copertura ${_visitPercent(report.observedMinutes * 100 / report.possibleMinutes)}',
  if (report.inRangePercent case final inRange?)
    'In fascia ${_visitPercent(inRange)} (${unit.format(report.low)}–${unit.format(report.high)} ${unit.label})',
  if (report.belowRangePercent case final below?)
    'Sotto fascia ${_visitPercent(below)}',
  if (report.aboveRangePercent case final above?)
    'Sopra fascia ${_visitPercent(above)}',
  if (report.gmiEstimates[90]?.gmiPercent case final gmi?)
    'GMI a 90 giorni ${_visitPercent(gmi)}'
  else
    'GMI a 90 giorni non disponibile',
];

Iterable<CarePattern> _visitPatterns(CareReport report) =>
    report.patterns.take(3);

String _patternTitle(CarePattern pattern) =>
    '${pattern.high ? 'Sopra' : 'Sotto'} fascia · ${_two(pattern.hour)}:00–${_two(pattern.hour + 3)}:00';

String _patternDays(CarePattern pattern) =>
    '${pattern.dates.length} giorni su ${pattern.eligibleDays} con copertura sufficiente';

CareVisitEpisode careVisitEpisodeFromReport(
  CareReport report, {
  required String id,
  required String title,
  required DateTime start,
  required DateTime end,
  String note = '',
}) => CareVisitEpisode(
  id: id,
  title: title,
  start: start,
  end: end,
  source: _reportSource(report),
  note: note,
  readings: [
    for (final row in report.readings)
      if (!row.timestamp.isBefore(start) && row.timestamp.isBefore(end)) row,
  ],
);

class _VisitReportSummary extends StatelessWidget {
  const _VisitReportSummary({
    required this.report,
    required this.unit,
    required this.onAdd,
    this.onOpenReport,
  });

  final CareReport report;
  final GlucoseUnit unit;
  final ValueChanged<CareVisitEpisode>? onAdd;
  final ValueChanged<CareReport>? onOpenReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Riepilogo 90 giorni', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('${_reportPeriod(report)} · ${_reportSource(report)}'),
            if (report.notice case final notice?) Text(notice),
            const SizedBox(height: 8),
            if (report.readings.isEmpty)
              const Text(
                'Non ci sono letture del sensore da riepilogare in questo periodo.',
              )
            else ...[
              for (final metric in _visitMetrics(report, unit)) Text(metric),
              const SizedBox(height: 14),
              Text(
                'Andamenti da discutere',
                style: theme.textTheme.titleMedium,
              ),
              if (report.patterns.isEmpty)
                const Text(
                  'Nessun andamento ricorrente con copertura sufficiente.',
                ),
              for (final pattern in _visitPatterns(report)) ...[
                const SizedBox(height: 10),
                Text(_patternTitle(pattern), style: theme.textTheme.titleSmall),
                Text(_patternDays(pattern)),
                if (pattern.dates.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onAdd == null
                          ? null
                          : () {
                              final date = pattern.dates.last;
                              final start = DateTime(
                                date.year,
                                date.month,
                                date.day,
                                pattern.hour,
                              );
                              final end = DateTime(
                                date.year,
                                date.month,
                                date.day,
                                pattern.hour + 3,
                              );
                              onAdd!(
                                careVisitEpisodeFromReport(
                                  report,
                                  id: 'pattern-${start.millisecondsSinceEpoch}-${pattern.high}',
                                  title: _patternTitle(pattern),
                                  start: start,
                                  end: end,
                                  note: _patternDays(pattern),
                                ),
                              );
                            },
                      icon: const Icon(Icons.add_chart_outlined),
                      label: Text(
                        'Aggiungi curva del ${_two(pattern.dates.last.day)}/${_two(pattern.dates.last.month)}',
                      ),
                    ),
                  ),
              ],
            ],
            if (onOpenReport case final open?)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => open(report),
                  child: const Text('Apri report completo'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
