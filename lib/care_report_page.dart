// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/semantics.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'care_data.dart';
import 'care_pdf_brand.dart';
import 'care_report.dart';
import 'glucose.dart';

part 'care_hour_chart.dart';

const _bandCount = 8;
const _daysPerPage = 14;

String _two(int number) => number.toString().padLeft(2, '0');
String _shortDate(DateTime date) => '${_two(date.day)}/${_two(date.month)}';
String _date(DateTime date) => '${_shortDate(date)}/${date.year}';
String _time(DateTime date) => '${_two(date.hour)}:${_two(date.minute)}';
String _band(int hour) => '${_two(hour)}:00–${_two(hour + 3)}:00';
String _percent(double? percent) => percent == null
    ? '—'
    : '${percent.toStringAsFixed(1).replaceAll('.', ',')}%';
String _coverage(int observed, int possible) =>
    _percent(possible > 0 ? 100 * observed / possible : null);
String _gmiCoverage(CareGmiEstimate estimate) =>
    _percent((estimate.coveragePercent * 10).floor() / 10);

const _gmiLabNote =
    'Il GMI stima la glicata dalle letture del sensore. '
    'L’HbA1c misurata in laboratorio può essere diversa.';
const _gmiShortNote =
    'A 7 giorni il dato è indicativo e risente '
    'maggiormente delle variazioni recenti.';

String _range(CareReport report, GlucoseUnit unit) =>
    '${unit.format(report.low)}–${unit.format(report.high)} ${unit.label}';
String _period(CareReport report) =>
    '${_date(report.start)} – ${_date(report.days.lastOrNull?.date ?? report.end)}';

String _eventType(String kind) => switch (kind) {
  'meal' => 'Pasto',
  'insulin' => 'Insulina',
  'activity' => 'Attività',
  'symptom' => 'Sintomo',
  'glucose' => 'Glicemia manuale',
  _ => 'Nota',
};

String _eventText(CareEvent event) {
  final carbs = event.carbs;
  return [
    '${_time(event.at)} · ${_eventType(event.kind)} · ${event.label}',
    if (carbs != null)
      '${carbs.toStringAsFixed(1).replaceAll('.', ',')} g di carboidrati${event.estimated ? ' (stima)' : ''}',
    if (event.manualMgDl case final value?) '$value mg/dL',
    if (event.insulinUnits case final units?) '$units U registrate',
    if (event.note.isNotEmpty) event.note,
  ].join(' · ');
}

String _profileText(TherapyProfile profile) {
  final method = switch (profile.method) {
    'pen' => 'Penne',
    'pump' => 'Microinfusore',
    _ => 'Altra modalità',
  };
  return [
    '$method · dal ${_date(profile.effectiveAt)} alle ${_time(profile.effectiveAt)}',
    if (profile.insulin.isNotEmpty) 'Insulina: ${profile.insulin}',
    if (profile.basal.isNotEmpty) 'Basale registrata: ${profile.basal}',
    if (profile.details.isNotEmpty) profile.details,
  ].join('\n');
}

String _patternContext(CarePattern pattern) =>
    'Nella fascia o nelle 3 ore precedenti: pasti in ${pattern.mealDays}, '
    'insulina in ${pattern.insulinDays}, attività in ${pattern.activityDays}, '
    'sintomi in ${pattern.symptomDays} giorni. '
    'Profili terapeutici registrati: ${pattern.therapyVersions}.';

const _patternMethod =
    'Un andamento ricorrente richiede almeno 5 giorni con copertura della '
    'fascia pari al 70% o più e almeno 30 minuti fuori fascia in almeno 3 '
    'di quei giorni. Le coincidenze con il diario sono osservazioni temporali.';

class CareReportPage extends StatefulWidget {
  const CareReportPage({
    super.key,
    required this.loadReport,
    required this.unit,
    this.openPrivateSharing,
    this.onVisitDay,
    this.onPrepareVisit,
    this.initialReport,
  });

  final Future<CareReport> Function() loadReport;
  final VoidCallback? openPrivateSharing;
  final void Function(CareReport, CareReportDay)? onVisitDay;
  final ValueChanged<CareReport>? onPrepareVisit;
  final CareReport? initialReport;
  final GlucoseUnit unit;

  @override
  State<CareReportPage> createState() => _CareReportPageState();
}

class _CareReportPageState extends State<CareReportPage> {
  late CareReport? _report = widget.initialReport;
  String? _error;
  bool _loading = false;
  bool _exporting = false;
  int _shownDays = _daysPerPage;
  DateTime? _day;
  int _gmiDays = 90;

  Future<void> _generate() async {
    if (_loading) return;
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final result = await widget.loadReport();
      if (!mounted) return;
      setState(() {
        _report = result;
        _shownDays = _daysPerPage;
        _day = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Caricamento non riuscito. Riprova tra poco.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export(CareReport report) async {
    if (_exporting) return;
    bool diary = false;
    bool therapy = false;
    final selection = await showDialog<(bool, bool)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Scarica il report'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Il PDF include le stime GMI e le letture giorno per giorno. Scegli quali dettagli aggiungere.',
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Voci del diario'),
                  value: diary,
                  onChanged: (value) => update(() => diary = value ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Profili terapeutici'),
                  value: therapy,
                  onChanged: (value) => update(() => therapy = value ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, (diary, therapy)),
              child: const Text('Salva PDF'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selection == null) return;
    setState(() => _exporting = true);
    try {
      final bytes = await buildCareReportPdf(
        report,
        widget.unit,
        includeDiary: selection.$1,
        includeTherapy: selection.$2,
      );
      if (!mounted) return;
      final file = await FilePicker.saveFile(
        fileName:
            'GlucoFree-report-${report.end.year}-${_two(report.end.month)}-${_two(report.end.day)}.pdf',
        bytes: bytes,
        mimeType: 'application/pdf',
        dialogTitle: 'Salva il report GlucoFree',
      );
      if (mounted && file != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Report salvato.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossibile salvare il PDF.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final report = _report;
    return SingleChildScrollView(
      key: const PageStorageKey('care-report'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Report 90 giorni', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                report == null
                    ? 'Confronta le fasce orarie dei singoli giorni con il diario e con la terapia registrata.'
                    : '${_period(report)} · ${report.source}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (report != null)
                    FilledButton.icon(
                      onPressed: _exporting || _loading
                          ? null
                          : () => _export(report),
                      icon: const Icon(Icons.download_outlined),
                      label: Text(
                        _exporting ? 'Preparazione del PDF…' : 'Scarica PDF',
                      ),
                    ),
                  if (report == null)
                    FilledButton.icon(
                      onPressed: _loading ? null : _generate,
                      icon: const Icon(Icons.insert_chart_outlined),
                      label: const Text('Genera report'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: _loading ? null : _generate,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Aggiorna'),
                    ),
                  if (report != null && widget.onPrepareVisit != null)
                    OutlinedButton.icon(
                      onPressed: _loading
                          ? null
                          : () => widget.onPrepareVisit!(report),
                      icon: const Icon(Icons.bookmark_outline),
                      label: const Text('Prepara la visita'),
                    ),
                  if (widget.openPrivateSharing case final share?)
                    TextButton.icon(
                      onPressed: share,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Condivisione clinica'),
                    ),
                ],
              ),
              if (_loading) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(
                  semanticsLabel: 'Preparazione del report',
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Text(error, style: TextStyle(color: colors.error)),
              ],
              if (report != null) ...[
                if (report.simulated || report.notice != null) ...[
                  const SizedBox(height: 16),
                  _Notice(
                    text: [
                      if (report.simulated) 'Dati simulati (Sandbox).',
                      ?report.notice,
                    ].join(' '),
                  ),
                ],
                const SizedBox(height: 24),
                _GmiCard(
                  estimates: report.gmiEstimates,
                  selectedDays: _gmiDays,
                  onSelected: (days) => setState(() => _gmiDays = days),
                ),
                const SizedBox(height: 24),
                _Summary(report: report, unit: widget.unit),
                const SizedBox(height: 24),
                _HourlyProfile(
                  averages: report.hourlyAverages,
                  unit: widget.unit,
                ),
                const SizedBox(height: 28),
                _Patterns(report: report),
                const SizedBox(height: 30),
                Text('Giorno per giorno', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Valori medi per fascia di 3 ore, in ${widget.unit.label}. Tocca una data per vedere letture e contesto.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                const _Legend(),
                const SizedBox(height: 12),
                _DayMatrix(
                  days: report.days.reversed
                      .take(_shownDays)
                      .toList(growable: false),
                  activeDate: _day,
                  onVisit: widget.onVisitDay == null
                      ? null
                      : (day) => widget.onVisitDay!(report, day),
                  onDay: (day) =>
                      setState(() => _day = _day == day.date ? null : day.date),
                  unit: widget.unit,
                ),
                if (_shownDays < report.days.length) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _shownDays += _daysPerPage),
                      icon: const Icon(Icons.expand_more),
                      label: Text(
                        'Mostra altri ${math.min(_daysPerPage, report.days.length - _shownDays)} giorni',
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 20, color: colors.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

class _GmiCard extends StatelessWidget {
  const _GmiCard({
    required this.estimates,
    required this.selectedDays,
    required this.onSelected,
  });

  final Map<int, CareGmiEstimate> estimates;
  final int selectedDays;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final estimate = estimates[selectedDays]!;
    final gmi = estimate.gmiPercent;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Glicata stimata (GMI)', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final days in careGmiPeriods)
                  ChoiceChip(
                    label: Text('$days giorni'),
                    selected: selectedDays == days,
                    onSelected: (selected) {
                      if (selected) onSelected(days);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (gmi != null)
                    Text(
                      _percent(gmi),
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: colors.primary,
                      ),
                    )
                  else
                    Text(
                      'Dati insufficienti',
                      style: theme.textTheme.titleLarge,
                    ),
                  const SizedBox(height: 4),
                  Text(
                    'Copertura CGM ${_gmiCoverage(estimate)} negli ultimi $selectedDays giorni',
                  ),
                  if (gmi == null)
                    const Text(
                      'Serve almeno il $careGmiMinimumCoverage% di copertura nel periodo.',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              selectedDays == 7 ? '$_gmiLabNote $_gmiShortNote' : _gmiLabNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report, required this.unit});
  final CareReport report;
  final GlucoseUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final observed = report.observedMinutes;
    final possible = report.possibleMinutes;
    final ratio = possible <= 0
        ? 0.0
        : (observed / possible).clamp(0, 1).toDouble();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Copertura delle letture', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              _coverage(observed, possible),
              style: theme.textTheme.displaySmall,
            ),
            Text(
              '$observed di $possible minuti nel periodo',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              borderRadius: BorderRadius.circular(3),
              semanticsLabel: 'Copertura delle letture',
            ),
            const SizedBox(height: 16),
            if (observed == 0)
              const Text(
                'Le letture disponibili non coprono intervalli sufficienti per calcolare le percentuali.',
              )
            else ...[
              Text(
                'Minuti osservati · fascia ${_range(report, unit)}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  Text('Sotto ${_percent(report.belowRangePercent)}'),
                  Text('In fascia ${_percent(report.inRangePercent)}'),
                  Text('Sopra ${_percent(report.aboveRangePercent)}'),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Patterns extends StatelessWidget {
  const _Patterns({required this.report});
  final CareReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Andamenti ricorrenti', style: theme.textTheme.titleLarge),
        if (report.patterns.isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            report.observedMinutes == 0
                ? 'Servono più letture del sensore per confrontare i giorni.'
                : 'Nessuna fascia soddisfa i criteri di ricorrenza con le letture disponibili.',
          ),
        ] else
          for (final pattern in report.patterns)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 12),
              expandedAlignment: Alignment.centerLeft,
              iconColor: theme.colorScheme.onSurface,
              title: Text(
                '${pattern.high ? 'Sopra' : 'Sotto'} fascia · ${_band(pattern.hour)}',
              ),
              subtitle: Text(
                '${pattern.dates.length} giorni su ${pattern.eligibleDays} confrontabili',
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(_patternContext(pattern)),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Date osservate · ${pattern.dates.map(_shortDate).join(', ')}',
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Da discutere alla visita · ${pattern.topic}'),
                ),
              ],
            ),
        const SizedBox(height: 10),
        Text(
          _patternMethod,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

enum _Signal {
  empty('—', 'Senza dati'),
  partial('·', 'Letture sparse'),
  low('↓', 'Anche sotto fascia'),
  mixed('↕', 'Sotto e sopra fascia'),
  inRange('=', 'In fascia'),
  high('↑', 'Anche sopra fascia');

  const _Signal(this.mark, this.label);
  final String mark;
  final String label;

  static _Signal forBand(CareBand band) {
    if (band.readingCount == 0 && band.mean == null) return empty;
    if (band.observedMinutes == 0) return partial;
    final below = (band.belowRangePercent ?? 0) > 0;
    final above = (band.aboveRangePercent ?? 0) > 0;
    if (below && above) return mixed;
    if (below) return low;
    if (above) return high;
    return inRange;
  }

  Color foreground(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return switch (this) {
      empty || partial => scheme.onSurfaceVariant,
      inRange => scheme.onPrimaryContainer,
      high => dark ? const Color(0xffffd09a) : const Color(0xff754418),
      low => dark ? const Color(0xffd5c8ff) : const Color(0xff554283),
      mixed => scheme.onSecondaryContainer,
    };
  }

  Color background(ColorScheme scheme) => switch (this) {
    empty => scheme.surfaceContainerLow,
    partial => scheme.surfaceContainerHighest,
    inRange => scheme.primaryContainer,
    high || low => Color.alphaBlend(
      foreground(scheme).withValues(alpha: 0.18),
      scheme.surface,
    ),
    mixed => scheme.secondaryContainer,
  };
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 14,
      runSpacing: 5,
      children: [
        for (final signal in _Signal.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: signal.background(theme.colorScheme),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        signal.mark,
                        style: TextStyle(
                          color: signal.foreground(theme.colorScheme),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(signal.label, style: theme.textTheme.labelSmall),
              ),
            ],
          ),
      ],
    );
  }
}

class _DayMatrix extends StatelessWidget {
  const _DayMatrix({
    required this.days,
    required this.activeDate,
    this.onVisit,
    required this.onDay,
    required this.unit,
  });

  final List<CareReportDay> days;
  final DateTime? activeDate;
  final ValueChanged<CareReportDay> onDay;
  final ValueChanged<CareReportDay>? onVisit;
  final GlucoseUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fontSize = theme.textTheme.labelSmall?.fontSize ?? 11;
    final scale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(fontSize) / fontSize,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(300.0 * scale, constraints.maxWidth);
        final expandable = _dayContent(theme, width, 56.0 * scale);
        return constraints.maxWidth < width
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: expandable,
              )
            : expandable;
      },
    );
  }

  Widget _dayContent(ThemeData theme, double width, double dateWidth) {
    final colors = theme.colorScheme;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: dateWidth,
                child: Text('Data', style: theme.textTheme.labelSmall),
              ),
              for (var index = 0; index < _bandCount; index++)
                Expanded(
                  child: Text(
                    _two(index * 3),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (final day in days) ...[
            Material(
              color: activeDate == day.date
                  ? colors.surfaceContainerHigh
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
              child: Semantics(
                button: true,
                selected: activeDate == day.date,
                child: InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => onDay(day),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: dateWidth,
                          child: Text(
                            _shortDate(day.date),
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                        for (final band in day.bands)
                          Expanded(
                            child: _BandCell(band: band, unit: unit),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (activeDate == day.date)
              _DayDetails(
                day: day,
                unit: unit,
                onVisit: onVisit == null ? null : () => onVisit!(day),
              ),
          ],
        ],
      ),
    );
  }
}

class _BandCell extends StatelessWidget {
  const _BandCell({required this.band, required this.unit});
  final CareBand band;
  final GlucoseUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signal = _Signal.forBand(band);
    final mean = band.mean;
    return Tooltip(
      message:
          '${_band(band.hour)} · ${signal.label}'
          '${mean == null ? '' : ' · Media ${unit.format(mean)} ${unit.label}'}'
          ' · ${band.observedMinutes}/${band.possibleMinutes} min',
      child: Container(
        alignment: Alignment.center,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          color: signal.background(scheme),
          border: band.observedMinutes < band.possibleMinutes * 0.7
              ? Border.all(color: scheme.outlineVariant)
              : null,
        ),
        child: Text(
          mean == null || band.observedMinutes == 0
              ? signal.mark
              : unit.format(mean),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: signal.foreground(scheme),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _DayDetails extends StatelessWidget {
  const _DayDetails({required this.day, required this.unit, this.onVisit});
  final CareReportDay day;
  final GlucoseUnit unit;
  final VoidCallback? onVisit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_date(day.date)} · ${day.readingCount} letture · ${_coverage(day.observedMinutes, day.possibleMinutes)} di copertura',
            style: theme.textTheme.titleSmall,
          ),
          if (onVisit != null &&
              (day.readingCount > 0 || day.events.isNotEmpty))
            TextButton.icon(
              onPressed: onVisit,
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('Porta alla visita'),
            ),
          const SizedBox(height: 6),
          for (final band in day.bands.where(
            (band) => band.readingCount > 0 || band.mean != null,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                [
                  _band(band.hour),
                  if (band.mean case final mean?)
                    'Media ${unit.format(mean)} ${unit.label}',
                  '${band.readingCount} letture',
                  if (band.minimum case final min?) 'min ${unit.format(min)}',
                  if (band.maximum case final max?) 'max ${unit.format(max)}',
                  '${band.observedMinutes}/${band.possibleMinutes} min',
                ].join(' · '),
              ),
            ),
          for (final (label, lines) in [
            ('Diario', day.events.map(_eventText)),
            ('Terapia registrata', day.profiles.map(_profileText)),
          ]) ...[
            const SizedBox(height: 9),
            Text(label, style: theme.textTheme.titleSmall),
            if (lines.isEmpty) const Text('Nessuna voce registrata.'),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(line),
              ),
          ],
        ],
      ),
    );
  }
}

String _pdfSafe(String text) => text
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('’', "'")
    .replaceAll('…', '...')
    .replaceAllMapped(
      RegExp(r'[^\x09\x0A\x0D\x20-\x7E\xA0-\xFF]+'),
      (_) => '?',
    );

Future<Uint8List> buildCareReportPdf(
  CareReport report,
  GlucoseUnit unit, {
  bool includeDiary = false,
  bool includeTherapy = false,
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/report/roboto-regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/report/roboto-bold.ttf'),
  );
  final logo = await loadCarePdfLogo();
  final document = pw.Document(
    title: 'GlucoFree - Report 90 giorni',
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  final text = pw.TextStyle(font: regular, fontSize: 10);
  final label = pw.TextStyle(font: bold, fontSize: 12);
  final muted = pw.TextStyle(color: PdfColors.grey700, fontSize: 8);

  pw.Widget body(String value, {pw.TextStyle? style}) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 5),
    child: pw.Text(_pdfSafe(value), style: style ?? text),
  );

  String pdfBand(CareBand band) {
    final mean = band.mean;
    if (mean == null) return band.readingCount == 0 ? '-' : 'punt.';
    if (band.observedMinutes == 0) return 'punt.';
    return '${unit.format(mean)}\n${_coverage(band.observedMinutes, band.possibleMinutes)}';
  }

  final details = <pw.Widget>[];
  if (includeDiary || includeTherapy) {
    details.add(body('Dettagli selezionati', style: label));
    final seenProfiles = <String>{};
    for (final day in report.days.reversed) {
      final profiles = includeTherapy
          ? day.profiles
                .where((profile) => seenProfiles.add(profile.id))
                .toList()
          : const <TherapyProfile>[];
      if (profiles.isEmpty && (!includeDiary || day.events.isEmpty)) continue;
      details.add(body(_date(day.date), style: label));
      for (final profile in profiles) {
        details.add(body(_profileText(profile)));
      }
      if (includeDiary) {
        for (final event in day.events) {
          details.add(body(_eventText(event)));
        }
      }
    }
    if (details.length == 1) {
      details.add(body('Nessun dettaglio registrato nel periodo.'));
    }
  }

  document.addPage(
    pw.MultiPage(
      maxPages: 300,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(35),
      header: (_) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Align(
          alignment: pw.Alignment.centerRight,
          child: carePdfBrand(logo, bold),
        ),
      ),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Pagina ${context.pageNumber}', style: muted),
      ),
      build: (context) => [
        body('Report 90 giorni', style: pw.TextStyle(font: bold, fontSize: 25)),
        body('${_period(report)} · ${report.source}'),
        if (report.simulated) body('Dati simulati (Sandbox).', style: label),
        if (report.notice case final notice?) body(notice),
        pw.SizedBox(height: 10),
        body('Glicata stimata (GMI)', style: label),
        for (final entry in report.gmiEstimates.entries)
          body(
            '${entry.key} giorni · '
            '${entry.value.gmiPercent == null ? 'Dati insufficienti' : _percent(entry.value.gmiPercent)} · '
            'Copertura CGM ${_gmiCoverage(entry.value)}',
          ),
        body(
          '$_gmiLabNote $_gmiShortNote '
          'La stima richiede almeno il $careGmiMinimumCoverage% di copertura nel periodo.',
          style: muted,
        ),
        pw.SizedBox(height: 10),
        body('Copertura e fascia impostata', style: label),
        body(
          'Copertura ${_coverage(report.observedMinutes, report.possibleMinutes)} · '
          '${report.observedMinutes}/${report.possibleMinutes} minuti. Fascia ${_range(report, unit)}.',
        ),
        if (report.observedMinutes > 0)
          body(
            'Minuti osservati · sotto ${_percent(report.belowRangePercent)} · '
            'in fascia ${_percent(report.inRangePercent)} · sopra ${_percent(report.aboveRangePercent)}.',
          ),
        pw.SizedBox(height: 10),
        body('Glicemia media per ora · ${unit.label}', style: label),
        body(_hourMethod, style: muted),
        if (report.hourlyAverages.any((hour) => hour.mean != null))
          _pdfHourlyChart(report.hourlyAverages, unit, regular, context)
        else
          body('Servono letture del sensore per mostrare il grafico.'),
        pw.SizedBox(height: 10),
        body('Andamenti ricorrenti', style: label),
        if (report.patterns.isEmpty)
          body('Nessuna fascia soddisfa i criteri di ricorrenza.'),
        for (final pattern in report.patterns) ...[
          body(
            '${pattern.high ? 'Sopra' : 'Sotto'} fascia · ${_band(pattern.hour)} · '
            '${pattern.dates.length}/${pattern.eligibleDays} giorni',
            style: label,
          ),
          body('Date osservate · ${pattern.dates.map(_shortDate).join(', ')}'),
          if (includeDiary || includeTherapy)
            body(
              [
                if (includeDiary)
                  'Nella fascia o nelle 3 ore precedenti: pasti in ${pattern.mealDays}, insulina in ${pattern.insulinDays}, '
                      'attività in ${pattern.activityDays}, sintomi in ${pattern.symptomDays} giorni.',
                if (includeTherapy)
                  'Profili terapeutici registrati: ${pattern.therapyVersions}.',
              ].join(' '),
            ),
          body('Da discutere alla visita · ${pattern.topic}'),
        ],
        body(_patternMethod, style: muted),
        pw.SizedBox(height: 10),
        body('Confronto giorno per giorno', style: label),
        body(
          'Orari di inizio delle fasce di 3 ore. Ogni cella indica la media in ${unit.label} '
          'e la copertura. La sigla punt. indica letture puntuali. Il trattino indica assenza di dati.',
          style: muted,
        ),
        pw.TableHelper.fromTextArray(
          headers: ['Data', for (var i = 0; i < _bandCount; i++) _two(i * 3)],
          data: [
            for (final day in report.days.reversed)
              [
                _shortDate(day.date),
                for (final band in day.bands) pdfBand(band),
              ],
          ],
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          headerStyle: label.copyWith(fontSize: 8),
          cellStyle: text.copyWith(fontSize: 8),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 3,
            vertical: 3,
          ),
          cellAlignments: {
            for (var index = 1; index <= _bandCount; index++)
              index: pw.Alignment.center,
          },
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(
              color: PdfColors.grey300,
              width: 0.5,
            ),
          ),
        ),
        if (details.isNotEmpty) ...[pw.SizedBox(height: 14), ...details],
      ],
    ),
  );
  return document.save();
}
