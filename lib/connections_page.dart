// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ble_diagnostics.dart';
import 'dexcom_connection.dart';
import 'dexcom_g7_connection.dart';
import 'g7_sensor_code.dart';
import 'sensor_setup.dart';

enum ClinicalService {
  clarity('Dexcom Clarity', 'https://clarity.dexcom.eu/'),
  libreView('Abbott LibreView', 'https://www.libreview.com/'),
  careLink('Medtronic CareLink', 'https://carelink.minimed.eu/'),
  pancares('MicroTech Pancares', 'https://european.pancares.com/');

  const ClinicalService(this.label, this.portal);
  final String label;
  final String portal;
}

Future<bool> openServicePortal(BuildContext context, String url) async {
  try {
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      return true;
    }
  } catch (_) {
    // The platform may deny opening the external browser.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Impossibile aprire il servizio.')),
    );
  }
  return false;
}

class FollowerServicesPanel extends StatelessWidget {
  const FollowerServicesPanel({super.key, this.service});
  final ClinicalService? service;

  static const _services = [
    (
      provider: ClinicalService.clarity,
      name: 'Dexcom Follow',
      instructions: 'Apri Share nell’app Dexcom del sensore per inviare l’invito. Chi ti segue lo accetta in Dexcom Follow.',
      guide: 'https://www.dexcom.com/it-IT/5-apps-desktop',
      android: 'https://play.google.com/store/apps/details?id=com.dexcom.followglobal',
      ios: 'https://apps.apple.com/it/app/dexcom-follow/id6746294350',
    ),
    (
      provider: ClinicalService.libreView,
      name: 'Abbott LibreLinkUp',
      instructions: 'Invita una persona dal menu di condivisione dell’app Libre. Chi ti segue accetta l’invito in LibreLinkUp.',
      guide:
          'https://www.freestyle.abbott/it-it/products/dhts/librelinkup.html',
      android: 'https://play.google.com/store/apps/details?id=org.nativescript.LibreLinkUp',
      ios: 'https://apps.apple.com/it/app/librelinkup/id1234323923',
    ),
    (
      provider: ClinicalService.careLink,
      name: 'Medtronic CareLink Connect',
      instructions: 'Chi ti segue invia la richiesta da CareLink Connect usando il tuo nome utente CareLink. Puoi approvarla in CareLink Personal o nell’app compatibile.',
      guide: 'https://www.medtronic-diabetes.com/en-gb/help-centre/faqs/how-do-i-share-my-data-care-partners',
      android: 'https://play.google.com/store/apps/details?id=com.medtronic.diabetes.carepartner',
      ios: 'https://apps.apple.com/it/app/carelink-connect/id1467892577',
    ),
    (
      provider: ClinicalService.pancares,
      name: 'MicroTech LinX Share/Follow',
      instructions: 'Nell’app LinX apri Share/Follow dal profilo per invitare chi vuoi o accettare una condivisione.',
      guide: 'https://www.microtechmd.com/support/download/664/666',
      android: 'https://play.google.com/store/apps/details?id=com.microtech.aidexx.mgdl',
      ios: 'https://apps.apple.com/ie/app/linx-cgm/id6466264731',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Familiari e caregiver', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Completa la condivisione nell’app ufficiale del produttore.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in _services.where(
          (item) => service == null || item.provider == service,
        ))
          ExpansionTile(
            key: PageStorageKey(item.name),
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(item.name),
            children: [
              Text(item.instructions),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (label, url) in [
                    ('Guida ${item.name}', item.guide),
                    ('Google Play', item.android),
                    ('App Store', item.ios),
                  ])
                    OutlinedButton(
                      onPressed: () => openServicePortal(context, url),
                      child: Text(label),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
      ],
    );
  }
}

enum SensorModel {
  g6('Dexcom G6'),
  g7('Dexcom G7'),
  g7Extended('Dexcom G7 15 Day'),
  dexcomOne('Dexcom ONE'),
  dexcomOnePlus('Dexcom ONE+'),
  libre2('FreeStyle Libre 2 / 2 Plus'),
  libre3('FreeStyle Libre 3 / 3 Plus'),
  medtronic('Medtronic Guardian / Simplera'),
  other('Altro sensore');

  const SensorModel(this.label);
  final String label;
  bool get dexcom => index <= SensorModel.dexcomOnePlus.index;
  bool get libre => this == libre2 || this == libre3;
  bool get scanner => this == g6 || this == g7 || this == g7Extended;
}

class ConnectionsPage extends StatelessWidget {
  const ConnectionsPage({
    super.key,
    required this.model,
    required this.onModel,
    required this.dexcom,
    this.dexcomBle,
    this.service,
  });

  final SensorModel model;
  final ClinicalService? service;
  final ValueChanged<SensorModel> onModel;
  final DexcomConnection? dexcom;
  final DexcomG7Connection? dexcomBle;

  Future<void> _scan(BuildContext context, SensorModel model) async {
    final detected = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const SensorScanner()));
    if (detected == null || !context.mounted) return;
    final name = model.label;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Codice letto'),
        content: Text(
          'La fotocamera ha letto un codice. Completa l’abbinamento nell’app ufficiale $name. L’abbinamento è ancora da completare.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final connection = dexcom;
    final models = SensorModel.values
        .where(
          (item) => switch (service) {
            ClinicalService.clarity => item.dexcom,
            ClinicalService.libreView => item.libre,
            ClinicalService.careLink => item == SensorModel.medtronic,
            _ => true,
          },
        )
        .toList();
    final model = models.contains(this.model)
        ? this.model
        : service == ClinicalService.clarity
        ? SensorModel.g7
        : models.first;
    final bleDiagnostics = bleDiagnosticsEnabled;
    final g7CodeSetup =
        bleDiagnostics &&
        (model == SensorModel.g7 || model == SensorModel.g7Extended);
    final nativeScanner =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Connessioni', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 20),
        Text('Modello del sensore', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        DropdownButton<SensorModel>(
          value: model,
          isExpanded: true,
          onChanged: (selected) {
            if (selected != null) onModel(selected);
          },
          items: [
            for (final item in models)
              DropdownMenuItem(value: item, child: Text(item.label)),
          ],
        ),
        const SizedBox(height: 20),
        if (bleDiagnostics && model.dexcom) ...[
          if (g7CodeSetup)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.qr_code_scanner_rounded),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => G7SensorCodePage(modelName: model.label),
                  ),
                ),
                label: const Text('Codice del sensore G7'),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.bluetooth_searching_rounded),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const BleDiagnostics()),
              ),
              label: const Text('Diagnostica Bluetooth'),
            ),
          ),
          const SizedBox(height: 16),
        ],
        // ----- Abbinamento sensore -----
        _panel(context, [
          Text('Abbinamento del sensore', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (model.scanner) ...[
            Text(
              model == SensorModel.g6
                  ? 'Nell’app G6 segui la procedura del sensore e del trasmettitore. Usa il codice indicato sulla confezione.'
                  : 'Nell’app G7 inquadra il codice sull’applicatore o inserisci il codice di abbinamento di quattro cifre.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (nativeScanner && !g7CodeSetup)
              OutlinedButton.icon(
                onPressed: () => _scan(context, model),
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Verifica la lettura del codice'),
              ),
          ] else ...[
            Text(
              'Per avviare il sensore, segui la procedura dell’app ufficiale del produttore.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ], padding: 16),

        const SizedBox(height: 16),

        // ----- Account Dexcom (Cloud) -----
        if (model.dexcom) ...[
          _panel(context, [
            Row(
              children: [
                Icon(Icons.cloud_rounded, color: colors.primary, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Account Dexcom · Cloud',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Legge lo storico dal cloud Dexcom. Dati con circa 3 ore di ritardo. Richiede login nel browser.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (connection == null)
              Text(
                'L’accesso al servizio richiede una build con backend configurato.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              if (connection.sandbox)
                Text(
                  'Ambiente di prova Dexcom · Dati simulati',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              if (connection.busy) const LinearProgressIndicator(),
              if (connection.message case final message?)
                Semantics(liveRegion: true, child: Text(message)),
              if (connection.connected) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: connection.busy
                          ? null
                          : connection.synchronize,
                      child: const Text('Aggiorna letture'),
                    ),
                    TextButton(
                      onPressed: connection.busy ? null : connection.disconnect,
                      child: const Text('Disconnetti account'),
                    ),
                  ],
                ),
              ] else if (connection.awaitingBrowser) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: connection.busy ? null : connection.finish,
                      child: const Text('Ho completato l’accesso'),
                    ),
                    TextButton(
                      onPressed: connection.busy
                          ? null
                          : connection.cancelAttempt,
                      child: const Text('Annulla'),
                    ),
                  ],
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: connection.busy ? null : connection.connect,
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: const Text('Accedi con Dexcom'),
                ),
              ],
            ],
          ], padding: 16),

          const SizedBox(height: 16),
        ],

        // ----- Collegamento diretto BLE G7 -----
        if (model == SensorModel.g7 && dexcomBle != null) ...[
          _panel(context, [
            Row(
              children: [
                Icon(
                  Icons.bluetooth_connected_rounded,
                  color: const Color(0xff78e5bf),
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Collegamento diretto BLE · G7',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Abbina il sensore direttamente al telefono. Letture in tempo reale, offline.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (dexcomBle!.busy || dexcomBle!.hasSession) ...[
              if (dexcomBle!.hasSession) ...[
                Semantics(
                  liveRegion: true,
                  child: Chip(
                    label: Text(dexcomBle!.status),
                    avatar: const Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Color(0xff78e5bf),
                    ),
                    backgroundColor: const Color(0xff78e5bf)
                        .withValues(alpha: 0.15),
                    side: BorderSide(
                      color: const Color(0xff78e5bf).withValues(alpha: 0.4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.bluetooth_disabled_rounded, size: 18),
                  onPressed: dexcomBle!.busy ? null : dexcomBle!.disconnect,
                  label: const Text('Disconnetti sensore'),
                ),
              ] else ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
                Text(
                  dexcomBle!.status,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ] else ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.bluetooth_rounded, size: 18),
                onPressed: () => _openG7DirectPairing(context),
                label: const Text('Abbina sensore G7 via BLE'),
              ),
              const SizedBox(height: 8),
              Text(
                'Richiede credenziali del ricevitore Dexcom configurate in Preferenze.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ], padding: 16),

          const SizedBox(height: 16),
        ],
        Text('Report e condivisione', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        if (model.dexcom) ...[
          const Text(
            'Per collegare la clinica usa Clarity. Per invitare o rimuovere follower, apri Share nell’app Dexcom del sensore.',
          ),
          _serviceLinks(context, {
            'Apri Clarity': ClinicalService.clarity.portal,
          }),
        ] else if (model.libre) ...[
          const Text(
            'Accedi a LibreView e gestisci gli inviti LibreLinkUp nei servizi Abbott. Il collegamento dati da GlucoFree richiede un’integrazione autorizzata.',
          ),
          _serviceLinks(context, {
            'Apri LibreView': ClinicalService.libreView.portal,
          }),
        ] else if (model == SensorModel.medtronic) ...[
          const Text(
            'Per report e condivisione usa CareLink secondo la compatibilità del tuo dispositivo.',
          ),
          _serviceLinks(context, {
            'Apri CareLink': ClinicalService.careLink.portal,
            'App compatibili': 'https://www.medtronic-diabetes.com/it-IT/verifica-compatibilita-applicazione/ricerca',
          }),
        ] else
          const Text(
            'Consulta il servizio del produttore per l’accesso, i report e la condivisione.',
          ),
        const SizedBox(height: 24),
        FollowerServicesPanel(service: service),
      ],
    );
  }

  Future<void> _openG7DirectPairing(BuildContext context) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _G7PairingCodeDialog(),
    );
    if (code == null || !context.mounted) return;

    try {
      await dexcomBle?.setCredentials(pairingCode: code);
      final found = await dexcomBle?.searchAndWait(code) ?? false;
      if (!context.mounted) return;
      if (!found) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Non ho trovato un solo sensore G7. Avvicinalo al telefono e riprova.',
            ),
          ),
        );
        return;
      }
      await dexcomBle?.connect();
      if (!context.mounted) return;
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Errore: $e')));
    }
  }

  Widget _serviceLinks(BuildContext context, Map<String, String> services) =>
      Wrap(
        spacing: 8,
        children: [
          for (final entry in services.entries)
            OutlinedButton(
              onPressed: () => openServicePortal(context, entry.value),
              child: Text(entry.key),
            ),
        ],
      );
}

class _G7PairingCodeDialog extends StatefulWidget {
  const _G7PairingCodeDialog();

  @override
  State<_G7PairingCodeDialog> createState() => _G7PairingCodeDialogState();
}

class _G7PairingCodeDialogState extends State<_G7PairingCodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Codice di abbinamento G7'),
    content: TextField(
      controller: _controller,
      keyboardType: TextInputType.number,
      maxLength: 4,
      autofocus: true,
      decoration: const InputDecoration(
        labelText: 'Codice a quattro cifre',
        border: OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: () {
          final code = _controller.text.trim();
          if (hasG7PairingCodeFormat(code)) Navigator.pop(context, code);
        },
        child: const Text('Abbina'),
      ),
    ],
  );
}

Widget _panel(
  BuildContext context,
  List<Widget> children, {
  double padding = 18,
}) => Material(
  color: Theme.of(context).colorScheme.surfaceContainerLow,
  clipBehavior: Clip.antiAlias,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
  ),
  child: Padding(
    padding: EdgeInsets.all(padding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  ),
);
