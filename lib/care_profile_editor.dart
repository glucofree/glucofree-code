// SPDX-License-Identifier: GPL-3.0-only

part of 'care_page.dart';

class _BasalEditorRow {
  _BasalEditorRow(this.time, [String amount = ''])
    : amount = TextEditingController(text: amount);

  TimeOfDay time;
  final TextEditingController amount;
  int get minute => time.hour * 60 + time.minute;
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({this.profile});
  final TherapyProfile? profile;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  static const _modes = ['Manuale', 'Automatizzata', 'Non specificata'];
  static final _basalPattern = RegExp(r'^(\d\d):(\d\d) · ([\d,.]+) U(?:/h)?$');
  final _form = GlobalKey<FormState>();
  final _longInsulin = TextEditingController();
  final _fastInsulin = TextEditingController();
  final _otherInsulin = TextEditingController();
  final _device = TextEditingController();
  final _basalPatternName = TextEditingController();
  final _details = TextEditingController();
  final _freeBasal = TextEditingController();
  final _slots = <_BasalEditorRow>[];
  late DateTime _effectiveDate;
  late String _method;
  String _mode = _modes.last;
  String? _error;

  @override
  void initState() {
    super.initState();
    final prior = widget.profile;
    _effectiveDate = prior?.effectiveAt ?? DateTime.now();
    _method = prior?.method ?? 'pen';
    if (prior == null) return;

    if (_method == 'pen') {
      final entries = prior.insulin.split('\n');
      _longInsulin.text = entries
          .firstWhere(
            (entry) => entry.startsWith('Basale · '),
            orElse: () => '',
          )
          .replaceFirst('Basale · ', '');
      _fastInsulin.text = entries
          .firstWhere(
            (entry) => entry.startsWith('Rapida · '),
            orElse: () => '',
          )
          .replaceFirst('Rapida · ', '');
      if (_longInsulin.text.isEmpty && _fastInsulin.text.isEmpty) {
        _fastInsulin.text = prior.insulin;
      }
    } else {
      _otherInsulin.text = prior.insulin;
    }

    final unmatched = <String>[];
    for (final line in prior.basal.split('\n')) {
      if (_method == 'pump' && line.startsWith('Profilo · ')) {
        _basalPatternName.text = line.substring('Profilo · '.length);
        continue;
      }
      final match = _basalPattern.firstMatch(line);
      final hour = int.tryParse(match?.group(1) ?? '');
      final minute = int.tryParse(match?.group(2) ?? '');
      if (_method != 'other' &&
          match != null &&
          hour != null &&
          hour < 24 &&
          minute != null &&
          minute < 60) {
        _slots.add(
          _BasalEditorRow(
            TimeOfDay(hour: hour, minute: minute),
            match.group(3)!,
          ),
        );
      } else if (line.isNotEmpty) {
        unmatched.add(line);
      }
    }
    _freeBasal.text = unmatched.join('\n');

    final details = <String>[];
    for (final line in prior.details.split('\n')) {
      if (_method == 'pump' && line.startsWith('Dispositivo · ')) {
        _device.text = line.substring('Dispositivo · '.length);
      } else if (_method == 'pump' &&
          line.startsWith('Modalità · ') &&
          _modes.contains(line.substring('Modalità · '.length))) {
        _mode = line.substring('Modalità · '.length);
      } else {
        details.add(line);
      }
    }
    _details.text = details.join('\n');
  }

  @override
  void dispose() {
    _longInsulin.dispose();
    _fastInsulin.dispose();
    _otherInsulin.dispose();
    _device.dispose();
    _basalPatternName.dispose();
    _details.dispose();
    _freeBasal.dispose();
    for (final slot in _slots) {
      slot.amount.dispose();
    }
    super.dispose();
  }

  String _clock(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Future<void> _selectTime(_BasalEditorRow slot) async {
    final time = await showTimePicker(context: context, initialTime: slot.time);
    if (time != null && mounted) {
      setState(() {
        slot.time = time;
        _error = null;
      });
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final slots = _method == 'other' ? <_BasalEditorRow>[] : [..._slots];
    if (slots.map((entry) => entry.minute).toSet().length != slots.length) {
      setState(() => _error = 'Ogni orario può comparire una volta sola.');
      return;
    }
    slots.sort((left, right) => left.minute.compareTo(right.minute));
    final insulin = switch (_method) {
      'pen' => [
        if (_longInsulin.text.trim().isNotEmpty)
          'Basale · ${_longInsulin.text.trim()}',
        if (_fastInsulin.text.trim().isNotEmpty)
          'Rapida · ${_fastInsulin.text.trim()}',
      ].join('\n'),
      _ => _otherInsulin.text.trim(),
    };
    final basal = [
      if (_method == 'pump' && _basalPatternName.text.trim().isNotEmpty)
        'Profilo · ${_basalPatternName.text.trim()}',
      for (final slot in slots)
        '${_clock(slot.time)} · ${slot.amount.text.trim().replaceAll('.', ',')} ${_method == 'pump' ? 'U/h' : 'U'}',
      if (_freeBasal.text.trim().isNotEmpty) _freeBasal.text.trim(),
    ].join('\n');
    final details = [
      if (_method == 'pump' && _device.text.trim().isNotEmpty)
        'Dispositivo · ${_device.text.trim()}',
      if (_method == 'pump' && _mode != _modes.last) 'Modalità · $_mode',
      if (_details.text.trim().isNotEmpty) _details.text.trim(),
    ].join('\n');
    Navigator.pop(
      context,
      TherapyProfile(
        id: widget.profile?.id ?? newCareId(),
        effectiveAt: _effectiveDate,
        method: _method,
        insulin: insulin,
        basal: basal,
        details: details,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _CareEditor(
    title: widget.profile == null ? 'Registra terapia' : 'Modifica profilo',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Data di entrata in vigore',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            _DateButton(
              date: _effectiveDate,
              onChanged: (value) => setState(() => _effectiveDate = value),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'Somministrazione'),
              isExpanded: true,
              items: [
                for (final entry in _therapyMethods.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) {
                if (value == null || value == _method) return;
                setState(() {
                  _method = value;
                  _error = null;
                  for (final slot in _slots) {
                    // Input fields can finish their transition before disposal.
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => slot.amount.dispose(),
                    );
                  }
                  _slots.clear();
                  _freeBasal.clear();
                });
              },
            ),
            const SizedBox(height: 16),
            if (_method == 'pen') ...[
              _text(_longInsulin, 'Insulina basale'),
              const SizedBox(height: 12),
              _text(_fastInsulin, 'Insulina rapida'),
            ] else ...[
              _text(_otherInsulin, 'Insulina usata'),
              if (_method == 'pump') ...[
                const SizedBox(height: 12),
                _text(_device, 'Modello del microinfusore'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _mode,
                  decoration: const InputDecoration(
                    labelText: 'Modalità del microinfusore',
                  ),
                  isExpanded: true,
                  items: [
                    for (final mode in _modes)
                      DropdownMenuItem(value: mode, child: Text(mode)),
                  ],
                  onChanged: (value) =>
                      setState(() => _mode = value ?? _modes.last),
                ),
              ],
            ],
            const SizedBox(height: 24),
            if (_method != 'other') ...[
              Text(
                _method == 'pump'
                    ? 'Profilo basale programmato'
                    : 'Somministrazioni basali',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                _method == 'pump'
                    ? 'Indica l’ora d’inizio e le unità per ora di ogni fascia.'
                    : 'Indica l’orario abituale e le unità della basale che usi.',
              ),
              const SizedBox(height: 10),
              if (_method == 'pump') ...[
                _text(_basalPatternName, 'Nome del profilo basale'),
                const SizedBox(height: 10),
              ],
              for (final slot in _slots) _slot(slot),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _slots.length >= 24
                      ? null
                      : () => setState(() {
                          _slots.add(
                            _BasalEditorRow(
                              _slots.isEmpty
                                  ? const TimeOfDay(hour: 0, minute: 0)
                                  : TimeOfDay.now(),
                            ),
                          );
                        }),
                  icon: const Icon(Icons.add),
                  label: Text(
                    _method == 'pump' ? 'Aggiungi fascia' : 'Aggiungi orario',
                  ),
                ),
              ),
            ],
            if (_method == 'other' || _freeBasal.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              _text(
                _freeBasal,
                'Altre informazioni sulla basale',
                multiline: true,
              ),
            ],
            const SizedBox(height: 14),
            _text(
              _details,
              'Note sulla terapia (facoltative)',
              multiline: true,
            ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: _save,
                child: const Text('Salva profilo'),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _text(
    TextEditingController controller,
    String label, {
    bool multiline = false,
  }) => TextFormField(
    controller: controller,
    minLines: multiline ? 2 : 1,
    maxLines: multiline ? 4 : 1,
    maxLength: multiline ? 500 : 100,
    decoration: InputDecoration(labelText: label, counterText: ''),
  );

  Widget _slot(_BasalEditorRow slot) => Padding(
    key: ObjectKey(slot),
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton(
          onPressed: () => _selectTime(slot),
          child: Text(_clock(slot.time)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextFormField(
            controller: slot.amount,
            decoration: InputDecoration(
              labelText: _method == 'pump' ? 'U/h' : 'Unità',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) {
              final amount = _parseQuantity(value ?? '');
              return amount != null && amount >= 0 ? null : 'Valore richiesto.';
            },
          ),
        ),
        IconButton(
          tooltip: 'Rimuovi orario',
          onPressed: () => setState(() {
            _slots.remove(slot);
            _error = null;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => slot.amount.dispose(),
            );
          }),
          icon: const Icon(Icons.close),
        ),
      ],
    ),
  );
}
