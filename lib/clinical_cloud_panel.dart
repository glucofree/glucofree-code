// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'clinical_sync.dart';
import 'glucose.dart';

class ClinicalCloudPanel extends StatefulWidget {
  const ClinicalCloudPanel({
    super.key,
    required this.sync,
    required this.history,
  });
  final ClinicalSync sync;
  final List<GlucoseReading> history;

  @override
  State<ClinicalCloudPanel> createState() => _ClinicalCloudPanelState();
}

class _ClinicalCloudPanelState extends State<ClinicalCloudPanel> {
  final _key = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    await widget.sync.activate(_key.text, widget.history);
    if (mounted && widget.sync.configured) _key.clear();
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Copiato negli appunti.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.sync;
    final expires = sync.shareExpires;
    final activeShare = expires != null && expires.isAfter(DateTime.now());
    final busy = sync.managing;
    final last = sync.lastUploaded;
    final code = sync.shareCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cloud privato di GlucoFree',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Se attivi il cloud, GlucoFree carica lo storico disponibile e le nuove letture '
          'mentre l’app è in esecuzione. Puoi mettere in pausa il caricamento in qualsiasi momento.',
        ),
        const SizedBox(height: 12),
        if (!sync.configured) ...[
          TextField(
            controller: _key,
            enabled: !busy,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Chiave personale di sincronizzazione',
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (sync.enabled)
              OutlinedButton(
                onPressed: busy ? null : sync.pause,
                child: const Text('Metti in pausa'),
              )
            else
              FilledButton(
                onPressed: busy ? null : _activate,
                child: const Text('Attiva sincronizzazione'),
              ),
          ],
        ),
        if (sync.configured) ...[
          const SizedBox(height: 12),
          Text(switch ((sync.enabled, sync.syncing)) {
            (false, _) => 'Caricamento in pausa',
            (true, true) => 'Caricamento in corso',
            (true, false) => 'Caricamento automatico attivo',
          }),
          if (sync.pendingCount > 0)
            Text('In coda: ${sync.pendingCount} letture'),
          if (last != null)
            Text(
              'Ultimo invio alle ${TimeOfDay.fromDateTime(last).format(context)}',
            ),
          const SizedBox(height: 16),
          Text(
            'Condividi per la visita',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          const Text(
            'Il codice apre lo storico in sola lettura per 7 giorni. '
            'Condividilo con il diabetologo. Un nuovo codice sostituisce quello precedente.',
          ),
          if (activeShare)
            Text(
              'Accesso valido fino al ${MaterialLocalizations.of(context).formatCompactDate(expires)} alle ${TimeOfDay.fromDateTime(expires).format(context)}.',
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: busy ? null : sync.createShare,
                child: Text(
                  activeShare ? 'Genera nuovo codice' : 'Genera codice',
                ),
              ),
              if (activeShare)
                OutlinedButton(
                  onPressed: busy ? null : sync.revokeShare,
                  child: const Text('Revoca accesso'),
                ),
              if (activeShare)
                OutlinedButton(
                  onPressed: () => _copy(sync.reportUrl.toString()),
                  child: const Text('Copia link'),
                ),
              if (activeShare && code != null)
                OutlinedButton(
                  onPressed: () => _copy(code),
                  child: const Text('Copia codice'),
                ),
            ],
          ),
        ],
        if (sync.message case final message?) ...[
          const SizedBox(height: 10),
          Semantics(liveRegion: true, child: Text(message)),
        ],
      ],
    );
  }
}
