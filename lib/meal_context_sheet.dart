// SPDX-License-Identifier: GPL-3.0-only

part of 'care_page.dart';

class _MealContextSheet extends StatelessWidget {
  const _MealContextSheet({
    required this.food,
    required this.load,
    required this.unit,
  });

  final String food;
  final Future<MealContext> load;
  final GlucoseUnit unit;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              'Pasti simili nel tuo diario',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              isPizza(food)
                  ? 'Pizza · ultimi 90 giorni'
                  : '$food · ultimi 90 giorni',
            ),
            const SizedBox(height: 16),
            FutureBuilder<MealContext>(
              future: load,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(),
                      SizedBox(height: 12),
                      Text('Cerco i pasti e le letture associate…'),
                    ],
                  );
                }
                final result = snapshot.data;
                if (result == null) {
                  return const Text(
                    'Diario temporaneamente indisponibile. Chiudi e riprova.',
                  );
                }
                return _MealHistorySummary(result: result, unit: unit);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _MealHistorySummary extends StatelessWidget {
  const _MealHistorySummary({required this.result, required this.unit});

  final MealContext result;
  final GlucoseUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final averages = result.averages;
    final count = result.matched == 0
        ? 'Nessun pasto simile registrato.'
        : result.matched == 1
        ? '1 pasto simile registrato.'
        : '${result.matched} pasti simili registrati.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(count),
        if (result.matched > 0) ...[
          const SizedBox(height: 8),
          Text(
            result.readingsUnavailable
                ? 'L’archivio del sensore non è disponibile. Puoi riaprire il confronto più tardi.'
                : result.source == null
                ? 'Nessuno storico del sensore disponibile per il confronto.'
                : '${result.compared} con letture confrontabili su ${result.matched}.',
          ),
          if (averages case final values?) ...[
            const SizedBox(height: 14),
            Text(
              'Glicemia media · ${unit.label}',
              style: theme.textTheme.titleSmall,
            ),
            Row(
              children: [
                Expanded(child: _value(theme, 'Prima', values.before)),
                Expanded(child: _value(theme, 'Dopo 2 h', values.twoHours)),
                Expanded(child: _value(theme, 'Dopo 4 h', values.fourHours)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Dati da ${result.source}. Le medie descrivono i dati registrati. Porzioni, attività e altri fattori possono cambiare da un pasto all’altro.',
            ),
          ] else if (result.source != null && !result.readingsUnavailable)
            const Text(
              'Servono almeno 3 pasti con letture prima e a circa 2 e 4 ore di distanza.',
            ),
          if (result.method != null &&
              result.source != null &&
              !result.readingsUnavailable) ...[
            const SizedBox(height: 8),
            const Text(
              'Il confronto usa il profilo terapeutico attuale ed esclude le finestre con altri pasti registrati.',
            ),
          ],
        ],
        if (result.curves.isNotEmpty) ...[
          const Divider(height: 30),
          _CompareMealCurves(curves: result.curves, unit: unit),
        ],
        if (result.method == 'pump' && isPizza(result.food)) ...[
          const Divider(height: 30),
          Text('Bolo esteso e combinato', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          const Text(
            'I pasti ricchi di grassi o proteine possono far salire la glicemia più tardi. Alcuni microinfusori possono distribuire il bolo nel tempo. Il bolo combinato ne eroga una parte subito e il resto gradualmente.',
          ),
          const SizedBox(height: 10),
          const Text(
            'Puoi parlarne con il team diabetologico e chiedere se la funzione è disponibile sul tuo microinfusore e in quali casi rientra nel tuo piano terapeutico.',
          ),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final url = Uri.parse('https://doi.org/10.2337/dc26-S005');
              try {
                if (await launchUrl(
                  url,
                  mode: LaunchMode.externalApplication,
                )) {
                  return;
                }
              } catch (_) {
                // Leave the user in the sheet when a browser is unavailable.
              }
              if (messenger.mounted) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Impossibile aprire la fonte.')),
                );
              }
            },
            child: const Text('Fonte · Standard ADA 2026'),
          ),
        ],
      ],
    );
  }

  Widget _value(ThemeData theme, String label, int mgDl) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 8),
      Text(label),
      Text(unit.format(mgDl), style: theme.textTheme.titleLarge),
    ],
  );
}

class _CompareMealCurves extends StatefulWidget {
  const _CompareMealCurves({required this.curves, required this.unit});
  final List<MealCurve> curves;
  final GlucoseUnit unit;

  @override
  State<_CompareMealCurves> createState() => _CompareMealCurvesState();
}

class _CompareMealCurvesState extends State<_CompareMealCurves> {
  late final _selected = <int>[0, if (widget.curves.length > 1) 1];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = [theme.colorScheme.primary, theme.colorScheme.tertiary];
    final local = MaterialLocalizations.of(context);
    String date(int index) {
      final at = widget.curves[index].at;
      return '${local.formatCompactDate(at)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Confronta le curve', style: theme.textTheme.titleMedium),
        const Text(
          'Scegli fino a due pasti. La linea verticale indica l’ora in cui hai mangiato.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (var index = 0; index < widget.curves.length; index++)
              FilterChip(
                label: Text(date(index)),
                selected: _selected.contains(index),
                onSelected: (include) => setState(() {
                  if (!include) {
                    if (_selected.length > 1) _selected.remove(index);
                  } else {
                    if (_selected.length == 2) _selected.removeLast();
                    _selected.add(index);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(widget.unit.label, style: theme.textTheme.labelSmall),
        GlucoseCurves(
          series: [
            for (final (colorIndex, index) in _selected.indexed)
              (points: widget.curves[index].points, color: colors[colorIndex]),
          ],
          unit: widget.unit,
          duration: mealCurveLength,
          labels: const ['−20 min', '4 h'],
          marker: 20 / 260,
        ),
        for (final (colorIndex, index) in _selected.indexed)
          Row(
            children: [
              Icon(Icons.horizontal_rule, size: 22, color: colors[colorIndex]),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  [
                    date(index),
                    widget.curves[index].title,
                    if (widget.curves[index].carbs case final number?)
                      '${_quantity(number)} g di carboidrati',
                  ].join(' · '),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
