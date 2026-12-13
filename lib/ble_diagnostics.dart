// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;

final _dexcomService = UUID.fromString('0000febc-0000-1000-8000-00805f9b34fb');
final _gattStatus = RegExp(r'(?:failed|disconnected) with status: (\d+)');

bool get bleDiagnosticsEnabled =>
    !kIsWeb &&
    kDebugMode &&
    defaultTargetPlatform == TargetPlatform.android &&
    const bool.fromEnvironment('CGM_BLE_DIAGNOSTICS');

bool isDexcomAdvertisement(Advertisement advertisement) =>
    advertisement.serviceUUIDs.contains(_dexcomService) ||
    advertisement.serviceData.containsKey(_dexcomService) ||
    advertisement.manufacturerSpecificData.any((data) => data.id == 0x00d0);

class BleDiagnostics extends StatefulWidget {
  const BleDiagnostics({super.key, this.central});

  final CentralManager? central;

  @override
  State<BleDiagnostics> createState() => _BleDiagnosticsState();
}

class _BleDiagnosticsState extends State<BleDiagnostics> {
  final _signals = <UUID, (Peripheral, int)>{};
  final _log = <String>[];
  final _clock = Stopwatch();
  AppLifecycleListener? _lifecycle;
  CentralManager? _central;
  Completer<void>? _stopRequest;
  String _message =
      'Avvia una ricerca per rilevare gli annunci Bluetooth Dexcom.';
  bool _offerSettings = false;
  bool _connecting = false;
  bool _cleanupUnconfirmed = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _requestStop);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _requestStop();
    super.dispose();
  }

  void _requestStop() {
    final request = _stopRequest;
    if (request != null && !request.isCompleted) request.complete();
  }

  void _record(String entry) {
    if (_log.length == 64) _log.removeAt(0);
    final seconds = (_clock.elapsedMilliseconds / 1000).toStringAsFixed(2);
    _log.add('+${seconds}s · $entry');
  }

  Future<void> _showLog() async {
    final log = _log.join('\n');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Log diagnostico'),
        content: SelectableText(log),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Chiudi'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: log));
              if (!mounted || !dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Log copiato.')));
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copia log'),
          ),
        ],
      ),
    );
  }

  Future<BluetoothLowEnergyState> _readyState(CentralManager central) async {
    var state = central.state;
    if (state == BluetoothLowEnergyState.unknown) {
      state = await central.stateChanged
          .map((event) => event.state)
          .timeout(const Duration(seconds: 8))
          .firstWhere((state) => state != BluetoothLowEnergyState.unknown);
    }
    if (state == BluetoothLowEnergyState.unauthorized &&
        await central.authorize()) {
      state = central.state;
      if (state == BluetoothLowEnergyState.unauthorized ||
          state == BluetoothLowEnergyState.unknown) {
        state = await central.stateChanged
            .map((event) => event.state)
            .timeout(const Duration(seconds: 8))
            .firstWhere(
              (state) =>
                  state == BluetoothLowEnergyState.poweredOn ||
                  state == BluetoothLowEnergyState.poweredOff,
            );
      }
    }
    return state;
  }

  Future<void> _scan() async {
    if (_stopRequest != null || _cleanupUnconfirmed) return;
    final stop = Completer<void>();
    setState(() {
      _signals.clear();
      _log.clear();
      _clock
        ..reset()
        ..start();
      _record('Scansione: verifica del Bluetooth.');
      _offerSettings = false;
      _stopRequest = stop;
      _message = 'Verifica del Bluetooth…';
    });

    StreamSubscription<DiscoveredEventArgs>? discoveries;
    StreamSubscription<BluetoothLowEnergyStateChangedEventArgs>? states;
    var started = false;
    var interrupted = false;
    var offerSettings = false;
    var result = 'Ricerca interrotta.';
    try {
      final central = _central ??= widget.central ?? CentralManager();
      final state = await _readyState(central);
      if (!mounted || stop.isCompleted) return;
      _record('Android: stato adattatore ${state.name}.');

      if (state != BluetoothLowEnergyState.poweredOn) {
        offerSettings = state == BluetoothLowEnergyState.unauthorized;
        result = switch (state) {
          BluetoothLowEnergyState.poweredOff =>
            'Attiva il Bluetooth e riprova.',
          BluetoothLowEnergyState.unauthorized =>
            'Consenti l’accesso ai dispositivi nelle vicinanze.',
          BluetoothLowEnergyState.unsupported =>
            'Bluetooth Low Energy non disponibile su questo telefono.',
          _ => 'Stato Bluetooth non disponibile. Riprova.',
        };
        return;
      }

      states = central.stateChanged.listen((event) {
        if (event.state != BluetoothLowEnergyState.poweredOn) {
          interrupted = true;
          _requestStop();
        }
      });
      discoveries = central.discovered.listen((event) {
        if (!mounted ||
            stop.isCompleted ||
            !isDexcomAdvertisement(event.advertisement)) {
          return;
        }
        setState(() {
          if (!_signals.containsKey(event.peripheral.uuid)) {
            _record('Scansione: rilevato annuncio Dexcom · ${event.rssi} dBm.');
          }
          _signals[event.peripheral.uuid] = (event.peripheral, event.rssi);
        });
      });
      await central.startDiscovery();
      started = true;
      if (mounted && !stop.isCompleted) {
        setState(() {
          _record('Scansione: avviata da Android.');
          _message = 'Ricerca in corso · massimo 45 secondi';
        });
      }
      await stop.future.timeout(const Duration(seconds: 45), onTimeout: () {});
      if (interrupted) {
        result = 'Il Bluetooth è diventato indisponibile durante la ricerca.';
      } else if (stop.isCompleted) {
        result = 'Ricerca interrotta.';
      } else {
        result = _signals.isEmpty
            ? 'Nessun annuncio Dexcom rilevato durante la ricerca.'
            : 'Ricerca completata.';
      }
    } catch (_) {
      result = 'Ricerca Bluetooth non riuscita. Verifica permessi e Bluetooth, poi riprova.';
    } finally {
      await states?.cancel();
      await discoveries?.cancel();
      if (started) {
        try {
          await _central!.stopDiscovery();
        } catch (_) {
          // The OS already stopped discovery if the adapter was turned off.
        }
      }
      if (mounted) {
        setState(() {
          _record('Scansione: $result Segnali rilevati: ${_signals.length}.');
          _message = result;
          _offerSettings = offerSettings;
          _stopRequest = null;
        });
      }
    }
  }

  Future<void> _connect(Peripheral peripheral) async {
    final central = _central;
    if (central == null || _stopRequest != null || _cleanupUnconfirmed) return;
    if (central.state != BluetoothLowEnergyState.poweredOn) {
      setState(() {
        _message = 'Bluetooth indisponibile. Riattivalo e ripeti la ricerca.';
        _record('Connessione: $_message');
      });
      return;
    }
    final stop = Completer<void>();
    setState(() {
      _stopRequest = stop;
      _connecting = true;
      _record('Connessione: richiesta BLE inviata ad Android.');
      _message = 'Tentativo di connessione BLE · massimo 15 secondi';
    });

    final observed = Completer<bool>();
    var disconnected = false;
    var cleanupUnconfirmed = false;
    final states = central.connectionStateChanged.listen((event) {
      if (event.peripheral.uuid != peripheral.uuid) return;
      disconnected = event.state == ConnectionState.disconnected;
      _record(
        'Android: collegamento ${disconnected ? 'disconnesso' : 'connesso'}.',
      );
      if (!observed.isCompleted) observed.complete(!disconnected);
    });
    final adapter = central.stateChanged.listen((event) {
      if (event.state != BluetoothLowEnergyState.poweredOn) _requestStop();
    });
    var result = 'Tentativo interrotto.';
    var discovering = false;
    try {
      final connected = await Future.any<bool?>([
        central.connect(peripheral).then((_) => observed.future),
        stop.future.then((_) => null),
      ]).timeout(const Duration(seconds: 15));
      if (connected == true && !disconnected && !stop.isCompleted) {
        discovering = true;
        _record('GATT: richiesta scoperta servizi.');
        if (mounted) {
          setState(
            () =>
                _message = 'Connessione BLE confermata. Ricerca servizi GATT…',
          );
        }
        final services = await Future.any<List<GATTService>?>([
          central.discoverGATT(peripheral),
          stop.future.then((_) => null),
        ]).timeout(const Duration(seconds: 10));
        if (services != null) {
          _record('GATT: Android ha restituito ${services.length} servizi.');
          _record('Autenticazione Dexcom: non avviata, integrazione assente.');
          _record('Letture: fase non raggiunta.');
          result =
              'Connessione BLE confermata · servizi GATT rilevati: ${services.length}. '
              'Abbinamento non avviato: integrazione di autenticazione Dexcom assente.';
        } else {
          result =
              'Connessione BLE confermata. Ricerca dei servizi interrotta.';
        }
      } else if (connected == false) {
        result = 'Android ha chiuso il collegamento prima di confermarlo.';
      } else if (connected == true && disconnected) {
        result = 'Il collegamento si è chiuso prima della ricerca dei servizi.';
      }
    } on TimeoutException {
      result = discovering
          ? 'Connessione BLE confermata. Tempo scaduto durante la ricerca dei servizi.'
          : 'Tempo scaduto. Nessuna conferma di connessione da Android.';
    } on PlatformException catch (error) {
      final status = _gattStatus.firstMatch(error.message ?? '')?.group(1);
      final failure = discovering
          ? 'Ricerca dei servizi GATT fallita'
          : 'Tentativo BLE fallito su Android';
      result = status == null ? '$failure.' : '$failure · stato GATT $status.';
    } catch (_) {
      result = discovering
          ? 'Ricerca dei servizi GATT fallita.'
          : 'Tentativo BLE fallito su Android.';
    } finally {
      _record('Esito: $result');
      if (!disconnected) {
        _record('Chiusura: richiesta disconnessione ad Android.');
        try {
          await central
              .disconnect(peripheral)
              .timeout(const Duration(seconds: 5));
          _record('Chiusura: richiesta completata da Android.');
        } catch (_) {
          cleanupUnconfirmed = !disconnected;
          if (cleanupUnconfirmed) _record('Chiusura: conferma non ricevuta.');
        }
      }
      await states.cancel();
      await adapter.cancel();
      if (mounted) {
        setState(() {
          _message = cleanupUnconfirmed
              ? '$result Chiusura del tentativo non confermata. Chiudi la build di test prima di riprovare.'
              : result;
          _cleanupUnconfirmed = cleanupUnconfirmed;
          _connecting = false;
          _stopRequest = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final signals = _signals.values.toList()
      ..sort((first, second) => second.$2.compareTo(first.$2));
    return Scaffold(
      appBar: AppBar(title: const Text('Diagnostica Bluetooth')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Ricerca sensori Dexcom',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Il test prova la connessione BLE e la scoperta dei servizi. Non autentica il sensore e non riceve letture del glucosio.',
            ),
            const SizedBox(height: 16),
            if (_stopRequest != null) const LinearProgressIndicator(),
            Semantics(liveRegion: true, child: Text(_message)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (_stopRequest == null)
                  FilledButton(
                    onPressed: _cleanupUnconfirmed ? null : _scan,
                    child: const Text('Avvia ricerca'),
                  )
                else
                  OutlinedButton(
                    onPressed: _requestStop,
                    child: const Text('Interrompi'),
                  ),
                if (_offerSettings)
                  TextButton(
                    onPressed: () async {
                      await _central?.showAppSettings();
                    },
                    child: const Text('Impostazioni app'),
                  ),
                if (_log.isNotEmpty && _stopRequest == null)
                  OutlinedButton.icon(
                    onPressed: _showLog,
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('Mostra log'),
                  ),
              ],
            ),
            for (var index = 0; index < signals.length; index++)
              ListTile(
                leading: const Icon(Icons.bluetooth_searching_rounded),
                title: Text('Segnale Dexcom ${index + 1}'),
                subtitle: Text('${signals[index].$2} dBm'),
                trailing: OutlinedButton(
                  onPressed: _stopRequest != null || _cleanupUnconfirmed
                      ? null
                      : () => _connect(signals[index].$1),
                  child: const Text('Prova connessione'),
                ),
              ),
            if (signals.isNotEmpty)
              Text(
                _stopRequest != null && !_connecting
                    ? 'Interrompi la ricerca per provare a collegarti.'
                    : 'Prova solo con il tuo sensore. Il segnale da solo non ne conferma l’identità.',
              ),
          ],
        ),
      ),
    );
  }
}
