// SPDX-License-Identifier: GPL-3.0-only

import 'package:material_ui/material_ui.dart';

import 'sensor_setup.dart';

final _pairingCodePattern = RegExp(r'^[0-9]{4}$');

// Observed G7 applicator layout. Decoder prefixes may precede the GS1 data,
// and a group separator can follow the serial number.
final _applicatorPattern = RegExp(
  r'^(?:\]d2|\]Q3)?\x1d?01[0-9]{14}21[0-9]{12}\x1d?11[0-9]{6}17[0-9]{6}240([0-9]{4})$',
);

bool hasG7PairingCodeFormat(String text) =>
    _pairingCodePattern.hasMatch(text.trim());

String? readG7ApplicatorCode(String payload) =>
    _applicatorPattern.firstMatch(payload.trim())?.group(1);

class G7SensorCodePage extends StatefulWidget {
  const G7SensorCodePage({super.key, required this.modelName});

  final String modelName;

  @override
  State<G7SensorCodePage> createState() => _G7SensorCodePageState();
}

class _G7SensorCodePageState extends State<G7SensorCodePage> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _validated = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const SensorScanner(decode: readG7ApplicatorCode),
      ),
    );
    if (!mounted || result == null) return;
    _form.currentState?.reset();
    _code.text = result;
    setState(() => _validated = false);
  }

  void _confirm() {
    final valid = _form.currentState?.validate() ?? false;
    setState(() => _validated = valid);
    if (valid) FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.modelName)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Codice di abbinamento',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Scansiona l’etichetta sull’applicatore del G7 oppure digita le quattro cifre stampate accanto al codice.',
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _scan,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scansiona codice'),
            ),
          ),
          const SizedBox(height: 12),
          Form(
            key: _form,
            child: TextFormField(
              controller: _code,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Codice a quattro cifre',
              ),
              validator: (value) => hasG7PairingCodeFormat(value ?? '')
                  ? null
                  : 'Inserisci esattamente quattro cifre.',
              onChanged: (_) {
                if (_validated) setState(() => _validated = false);
              },
              onFieldSubmitted: (_) => _confirm(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _confirm,
              child: const Text('Verifica il formato'),
            ),
          ),
          const SizedBox(height: 16),
          if (_validated)
            Semantics(
              liveRegion: true,
              child: const Text('Formato del codice valido.'),
            ),
          const Text(
            'Questa versione di prova verifica il codice. L’abbinamento Bluetooth diretto non è disponibile.',
          ),
        ],
      ),
    ),
  );
}
