// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'care_data.dart';
import 'care_pdf_brand.dart';
import 'care_report.dart';
import 'glucose.dart';
import 'glucose_curves.dart';

part 'care_visit_report.dart';

String _two(int value) => value.toString().padLeft(2, '0');
String _time(DateTime value) => '${_two(value.hour)}:${_two(value.minute)}';
String _stamp(DateTime value) =>
    '${_two(value.day)}/${_two(value.month)}/${value.year} ${_time(value)}';

class CareVisitPage extends StatefulWidget {
  const CareVisitPage({
    super.key,
    required this.store,
    required this.unit,
    this.episode,
    this.drawer,
    this.initialReport,
    this.loadReport,
    this.openReport,
  });

  final CareStore store;
  final GlucoseUnit unit;
  final Future<CareVisitEpisode>? episode;
  final Widget? drawer;
  final CareReport? initialReport;
  final Future<CareReport> Function()? loadReport;
  final ValueChanged<CareReport>? openReport;

  @override
  State<CareVisitPage> createState() => _CareVisitPageState();
}

class _CareVisitPageState extends State<CareVisitPage> {
  late final _questions = TextEditingController(
    text: widget.store.visitQuestions,
  );
  bool _adding = false;
  bool _writing = false;
  late CareReport? _report = widget.initialReport;
  bool _loadingReport = false;
  bool _reportError = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    if (widget.episode case final episode?) {
      _adding = true;
      await _add(episode);
    }
    if (mounted && _report == null) await _loadSummary();
  }

  Future<void> _loadSummary() async {
    final load = widget.loadReport;
    if (load == null || _loadingReport) return;
    setState(() {
      _loadingReport = true;
      _reportError = false;
    });
    try {
      final result = await load();
      if (mounted) setState(() => _report = result);
    } catch (_) {
      if (mounted) setState(() => _reportError = true);
    } finally {
      if (mounted) setState(() => _loadingReport = false);
    }
  }

  void _addCurve(CareVisitEpisode item) {
    if (_adding || _writing) return;
    setState(() => _adding = true);
    unawaited(_add(Future.value(item)));
  }

  Future<void> _add(Future<CareVisitEpisode> pending) async {
    try {
      final episode = await pending;
      if (!mounted) return;
      final items = widget.store.visitEpisodes;
      if (items.any((item) => item.id == episode.id)) {
        setState(() => _message = 'Episodio già presente.');
      } else if (items.length >= careVisitLimit) {
        setState(
          () => _message =
              'Puoi portare fino a $careVisitLimit episodi. Rimuovine uno e riapri quello da aggiungere.',
        );
      } else {
        await widget.store.putVisitEpisode(episode);
        if (mounted) {
          setState(() => _message = 'Episodio aggiunto alla visita.');
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Impossibile aggiungere l’episodio. Riprova.',
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  void dispose() {
    _questions.dispose();
    super.dispose();
  }

  Future<void> _write(Future<void> Function() task, String success) async {
    if (_writing) return;
    setState(() {
      _writing = true;
      _message = null;
    });
    try {
      await task();
      if (mounted && success.isNotEmpty) setState(() => _message = success);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Operazione non riuscita. Riprova.');
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _editNote(CareVisitEpisode item) async {
    var note = item.note;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nota per la visita'),
        content: TextFormField(
          initialValue: item.note,
          onChanged: (value) => note = value,
          maxLength: 180,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Nota'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, note.trim()),
            child: const Text('Salva'),
          ),
        ],
      ),
    );
    if (!mounted || value == null) return;
    await _write(
      () => widget.store.putVisitEpisode(
        CareVisitEpisode(
          id: item.id,
          title: item.title,
          start: item.start,
          end: item.end,
          source: item.source,
          note: value,
          readings: item.readings,
        ),
      ),
      'Nota salvata.',
    );
  }

  Future<void> _export() => _write(() async {
    await widget.store.putVisitQuestions(_questions.text.trim());
    if (!mounted) return;
    final bytes = await buildCareVisitPdf(
      widget.store.visitEpisodes,
      widget.store.visitQuestions,
      widget.unit,
      report: _report,
    );
    if (!mounted) return;
    final saved = await FilePicker.saveFile(
      fileName: 'GlucoFree-prepara-la-visita.pdf',
      bytes: bytes,
      mimeType: 'application/pdf',
      dialogTitle: 'Salva riepilogo visita',
    );
    if (mounted && saved != null) setState(() => _message = 'PDF salvato.');
  }, '');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final theme = Theme.of(context);
      final episodes = widget.store.visitEpisodes;
      final busy = _adding || _writing;
      final report = _report;
      if (!widget.store.ready) {
        return Scaffold(
          drawer: widget.drawer,
          appBar: _appBar(),
          body: Center(
            child: widget.store.error != null
                ? Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(widget.store.error!),
                  )
                : const CircularProgressIndicator(),
          ),
        );
      }
      final canExport =
          report?.readings.isNotEmpty == true ||
          episodes.isNotEmpty ||
          _questions.text.trim().isNotEmpty;
      return Scaffold(
        drawer: widget.drawer,
        appBar: _appBar(),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (report != null) ...[
                        _VisitReportSummary(
                          report: report,
                          unit: widget.unit,
                          onAdd: busy ? null : _addCurve,
                          onOpenReport: widget.openReport,
                        ),
                        const SizedBox(height: 22),
                      ] else if (_loadingReport || _reportError) ...[
                        Text(
                          'Riepilogo 90 giorni',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        if (_loadingReport)
                          const LinearProgressIndicator(
                            semanticsLabel: 'Caricamento letture del report',
                          )
                        else ...[
                          const Text(
                            'Riepilogo non disponibile. I tuoi episodi e le tue domande sono ancora qui.',
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: _loadSummary,
                              child: const Text('Riprova'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                      ],
                      Text(
                        'Episodi da discutere',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      if (episodes.isEmpty)
                        Text(
                          report?.patterns.isNotEmpty == true
                              ? 'Aggiungi una curva dal riepilogo o scegli Porta alla visita dal grafico, dal diario o dal report.'
                              : 'Scegli Porta alla visita dal grafico, dal diario o dal report.',
                        ),
                      if (_adding) const LinearProgressIndicator(),
                      if (_message case final message?)
                        Semantics(liveRegion: true, child: Text(message)),
                      for (final item in episodes) _episode(theme, item, busy),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _questions,
                        enabled: !busy,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 320,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Domande per la visita',
                        ),
                      ),
                      if (widget.store.error case final error?) Text(error),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: busy || _loadingReport || !canExport
                                ? null
                                : _export,
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Scarica PDF'),
                          ),
                          OutlinedButton(
                            onPressed:
                                busy ||
                                    _questions.text.trim() ==
                                        widget.store.visitQuestions
                                ? null
                                : () => _write(
                                    () => widget.store.putVisitQuestions(
                                      _questions.text.trim(),
                                    ),
                                    'Domande salvate.',
                                  ),
                            child: const Text('Salva domande'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  AppBar _appBar() => AppBar(
    title: const Text('Prepara la visita'),
    leading: const BackButton(),
    actions: [if (widget.drawer != null) const DrawerButton()],
  );

  Widget _episode(ThemeData theme, CareVisitEpisode item, bool busy) {
    final points = glucoseCurve(item.readings, item.start, item.end);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(item.title, style: theme.textTheme.titleMedium),
            Text('${_stamp(item.start)} – ${_stamp(item.end)}'),
            if (item.note.isNotEmpty) Text(item.note),
            if (points.isEmpty)
              const Text('Nessuna lettura disponibile per questo episodio.')
            else ...[
              Text('${item.source} · ${widget.unit.label}'),
              GlucoseCurves(
                series: [(points: points, color: theme.colorScheme.primary)],
                unit: widget.unit,
                duration: item.end.difference(item.start),
                labels: [_time(item.start), _time(item.end)],
              ),
            ],
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                TextButton(
                  onPressed: busy ? null : () => _editNote(item),
                  child: const Text('Modifica nota'),
                ),
                IconButton(
                  onPressed: busy
                      ? null
                      : () => _write(
                          () => widget.store.removeVisitEpisode(item.id),
                          'Episodio rimosso.',
                        ),
                  tooltip: 'Rimuovi dalla visita',
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<Uint8List> buildCareVisitPdf(
  List<CareVisitEpisode> episodes,
  String questions,
  GlucoseUnit unit, {
  CareReport? report,
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/report/roboto-regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/report/roboto-bold.ttf'),
  );
  final logo = await loadCarePdfLogo();
  final document = pw.Document(
    title: 'GlucoFree - Prepara la visita',
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  String exportText(String text) => text
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('’', "'")
      .replaceAll('…', '...')
      .replaceAllMapped(
        RegExp(r'[^\x09\x0A\x0D\x20-\x7E\xA0-\xFF]+'),
        (_) => '?',
      );
  final heading = pw.TextStyle(font: bold, fontSize: 13);
  final small = pw.TextStyle(font: regular, fontSize: 9);
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'Prepara la visita',
                  style: pw.TextStyle(font: bold, fontSize: 24),
                ),
              ),
              carePdfBrand(logo, bold),
            ],
          ),
          if (report != null) ...[
            pw.SizedBox(height: 9),
            pw.Text('Riepilogo 90 giorni', style: heading),
            pw.Text(
              exportText('${_reportPeriod(report)} · ${_reportSource(report)}'),
              style: small,
              maxLines: 2,
            ),
            if (report.readings.isEmpty)
              pw.Text('Nessuna lettura del sensore nel periodo.', style: small)
            else ...[
              pw.Text(
                exportText(_visitMetrics(report, unit).join(' · ')),
                style: small,
                maxLines: 2,
              ),
              for (final pattern in _visitPatterns(report))
                pw.Text(
                  exportText(
                    '${_patternTitle(pattern)} · ${_patternDays(pattern)}',
                  ),
                  style: small,
                  maxLines: 2,
                ),
            ],
            if (report.notice case final notice?)
              pw.Text(exportText(notice), style: small, maxLines: 2),
          ],
          if (questions.trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text('Domande per la visita', style: heading),
            pw.Text(exportText(questions.trim()), maxLines: 6, style: small),
          ],
          for (final episode in episodes.take(careVisitLimit)) ...[
            pw.SizedBox(height: 12),
            pw.Divider(color: PdfColors.grey300),
            pw.Text(exportText(episode.title), style: heading, maxLines: 2),
            pw.Text(
              '${_stamp(episode.start)} – ${_stamp(episode.end)}',
              style: small,
            ),
            if (episode.note.isNotEmpty)
              pw.Text(exportText(episode.note), maxLines: 3, style: small),
            if (glucoseCurve(episode.readings, episode.start, episode.end)
                case final points when points.isNotEmpty) ...[
              pw.Text('${episode.source} · ${unit.label}', style: small),
              _visitPdfPlot(
                episode,
                points,
                unit,
                regular,
                context,
                height: report == null ? 90 : 76,
              ),
            ] else
              pw.Text(
                'Nessuna lettura disponibile per questo episodio.',
                style: small,
              ),
          ],
        ],
      ),
    ),
  );
  return document.save();
}

pw.Widget _visitPdfPlot(
  CareVisitEpisode episode,
  List<CurvePoint> points,
  GlucoseUnit unit,
  pw.Font font,
  pw.Context context, {
  required double height,
}) {
  final axisFont = font.getFont(context);
  final limit =
      curveGap.inMilliseconds /
      episode.end.difference(episode.start).inMilliseconds;
  return pw.CustomPaint(
    size: PdfPoint(518, height),
    painter: (canvas, size) {
      const left = 28.0;
      const bottom = 16.0;
      double x(double fraction) => left + (size.x - left - 12) * fraction;
      double y(int value) =>
          bottom +
          (height - bottom - 8) * (value - curveMin) / (curveMax - curveMin);
      canvas.setFillColor(PdfColors.grey700);
      for (final value in [40, 160, 280, 400]) {
        canvas
          ..setStrokeColor(PdfColors.grey300)
          ..setLineWidth(.6)
          ..drawLine(x(0), y(value), x(1), y(value))
          ..strokePath()
          ..drawString(axisFont, 8, unit.format(value), 1, y(value) - 3);
      }
      canvas
        ..drawString(axisFont, 8, _time(episode.start), x(0), 2)
        ..drawString(axisFont, 8, _time(episode.end), x(1) - 20, 2)
        ..setStrokeColor(PdfColors.teal800)
        ..setFillColor(PdfColors.teal800)
        ..setLineWidth(1.25);
      CurvePoint? previous;
      for (final point in points) {
        if (previous != null && point.fraction - previous.fraction <= limit) {
          canvas
            ..drawLine(
              x(previous.fraction),
              y(previous.mgDl),
              x(point.fraction),
              y(point.mgDl),
            )
            ..strokePath();
        } else {
          canvas
            ..drawEllipse(x(point.fraction), y(point.mgDl), 1.4, 1.4)
            ..fillPath();
        }
        previous = point;
      }
    },
  );
}
