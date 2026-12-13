// SPDX-License-Identifier: GPL-3.0-only

import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:material_ui/material_ui.dart';

class SensorScanner extends StatefulWidget {
  const SensorScanner({super.key, this.decode});

  final String? Function(String)? decode;

  @override
  State<SensorScanner> createState() => _SensorScannerState();
}

class _SensorScannerState extends State<SensorScanner> {
  final _controller = MobileScannerController(
    formats: [BarcodeFormat.qrCode, BarcodeFormat.dataMatrix],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _detected = false;
  bool _unrecognized = false;

  void _onDetect(BarcodeCapture capture) {
    if (_detected) return;
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw == null || raw.isEmpty) continue;
      final decoded = widget.decode == null ? '' : widget.decode!(raw);
      if (decoded == null) {
        if (!_unrecognized) setState(() => _unrecognized = true);
        continue;
      }
      _detected = true;
      Navigator.of(context).pop(decoded);
      return;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scansiona l’etichetta')),
    body: SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Inquadra il codice del sensore. La verifica usa la fotocamera e termina alla prima lettura.',
            ),
          ),
          if (_unrecognized)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Etichetta G7 non riconosciuta. Inquadra il codice sull’applicatore oppure torna indietro e digita le quattro cifre.',
              ),
            ),
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Fotocamera non disponibile. Verifica il permesso nelle impostazioni del dispositivo.',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
