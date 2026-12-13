// SPDX-License-Identifier: GPL-3.0-only

part of 'care_page.dart';

class _LabelEditor extends StatefulWidget {
  const _LabelEditor();

  @override
  State<_LabelEditor> createState() => _LabelEditorState();
}

class _LabelEditorState extends State<_LabelEditor> {
  final _picker = ImagePicker();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _carbs = TextEditingController();
  final _portion = TextEditingController();
  String _unit = 'g';
  bool _busy = false;
  String? _message;

  bool get _hasScanner =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _scan(ImageSource source) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final image = await _picker.pickImage(
        source: source,
        maxWidth: 1800,
        maxHeight: 1800,
        imageQuality: 94,
        requestFullMetadata: false,
      );
      if (!mounted || image == null) return;
      final label = await readNutritionLabel(image.path);
      if (!mounted) return;
      setState(() {
        final carbs = label.carbs;
        if (carbs == null) {
          _message = 'Valore per 100 g o 100 ml non riconosciuto. Riprova o inseriscilo a mano.';
          return;
        }
        if (_unit != label.unit) _portion.clear();
        _unit = label.unit;
        _carbs.text = carbs.toString().replaceAll('.', ',');
        _message =
            'Controlla sulla confezione il valore letto prima di confermare.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = 'Lettura non riuscita. Riprova o inserisci il valore.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _validate(String? input, double max, {bool allowZero = false}) {
    final value = _parseQuantity(input ?? '');
    return value == null ||
            !value.isFinite ||
            value < 0 ||
            (!allowZero && value == 0) ||
            value > max
        ? 'Inserisci un valore valido.'
        : null;
  }

  @override
  void dispose() {
    _name.dispose();
    _carbs.dispose();
    _portion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Leggi etichetta'),
    content: Form(
      key: _form,
      onChanged: () => setState(() {}),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Usa la riga Carboidrati della tabella nutrizionale.'),
          if (_hasScanner) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _scan(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Scatta'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _scan(ImageSource.gallery),
                  child: const Text('Galleria'),
                ),
              ],
            ),
          ],
          if (_busy)
            const LinearProgressIndicator(semanticsLabel: 'Lettura etichetta'),
          if (_message case final message?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Semantics(liveRegion: true, child: Text(message)),
            ),
          TextFormField(
            controller: _name,
            enabled: !_busy,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Nome del prodotto (facoltativo)',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final unit in ['g', 'ml'])
                ChoiceChip(
                  label: Text('Per 100 $unit'),
                  selected: unit == _unit,
                  onSelected: _busy
                      ? null
                      : (selected) {
                          if (!selected || _unit == unit) return;
                          setState(() {
                            final hadValues =
                                _carbs.text.isNotEmpty ||
                                _portion.text.isNotEmpty;
                            _unit = unit;
                            _carbs.clear();
                            _portion.clear();
                            _message = hadValues
                                ? 'Inserisci i valori in $_unit per il nuovo calcolo.'
                                : null;
                          });
                        },
                ),
            ],
          ),
          TextFormField(
            controller: _carbs,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Carboidrati per 100 $_unit (g)',
            ),
            validator: (value) =>
                _validate(value, _unit == 'ml' ? 200 : 100, allowZero: true),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _portion,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Porzione consumata ($_unit)',
            ),
            validator: (value) => _validate(value, 3000),
          ),
          if ((_parseQuantity(_carbs.text), _parseQuantity(_portion.text))
              case (final double carbs, final double portion)
              when _validate(
                        _carbs.text,
                        _unit == 'ml' ? 200 : 100,
                        allowZero: true,
                      ) ==
                      null &&
                  _validate(_portion.text, 3000) == null) ...[
            const SizedBox(height: 12),
            Text(
              '${_quantity(carbs * portion / 100)} g di carboidrati',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: _busy
            ? null
            : () {
                if (!_form.currentState!.validate()) return;
                final name = _name.text.trim();
                Navigator.pop(
                  context,
                  CareMealItem(
                    name: name.isEmpty ? 'Prodotto confezionato' : name,
                    grams: _parseQuantity(_portion.text),
                    portionUnit: _unit,
                    carbsPer100g: _parseQuantity(_carbs.text),
                    source: 'Etichetta confermata',
                  ),
                );
              },
        child: const Text('Usa valore'),
      ),
    ],
  );
}
