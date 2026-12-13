// SPDX-License-Identifier: GPL-3.0-only

import 'package:material_ui/material_ui.dart';

class ColorPickerDialog extends StatefulWidget {
  const ColorPickerDialog({
    super.key,
    required this.initial,
    required this.title,
    required this.savedColors,
    required this.onSavedColorsChanged,
  });

  final int initial;
  final String title;
  final List<String> savedColors;
  final ValueChanged<List<String>> onSavedColorsChanged;

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  static const _limit = 5;
  static final _hex = RegExp(r'^#?([a-fA-F0-9]{6})$');
  final _form = GlobalKey<FormState>();
  late HSLColor _hsl = HSLColor.fromColor(Color(widget.initial));
  late final _controller = TextEditingController(text: _format(widget.initial));
  late final _saved = widget.savedColors
      .map(_parse)
      .whereType<int>()
      .toSet()
      .take(_limit)
      .toList();

  static int? _parse(String input) {
    final digits = _hex.firstMatch(input.trim())?.group(1);
    return digits == null ? null : 0xff000000 | int.parse(digits, radix: 16);
  }

  static String _format(int color) =>
      '#${(color & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _select(HSLColor color, {int? exact}) {
    setState(() {
      _hsl = color;
      _controller.text = _format(exact ?? color.toColor().toARGB32());
    });
  }

  void _saveColors() =>
      widget.onSavedColorsChanged(_saved.map(_format).toList());

  void _apply() {
    if (_form.currentState!.validate()) {
      Navigator.of(context).pop(_parse(_controller.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = _parse(_controller.text);
    final full = _saved.length == _limit;

    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final (icon, label) in const [
                    (Icons.swap_horiz_rounded, 'Saturazione'),
                    (Icons.swap_vert_rounded, 'Luminosità'),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16),
                        const SizedBox(width: 4),
                        Text(label, style: theme.textTheme.labelMedium),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _ColorPlane(
                color: _hsl,
                onChanged: (saturation, lightness) => _select(
                  _hsl.withSaturation(saturation).withLightness(lightness),
                ),
              ),
              const SizedBox(height: 12),
              Text('Tonalità · ${_hsl.hue.round()}°'),
              Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 12,
                    right: 12,
                    height: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xffff0000),
                            Color(0xffffff00),
                            Color(0xff00ff00),
                            Color(0xff00ffff),
                            Color(0xff0000ff),
                            Color(0xffff00ff),
                            Color(0xffff0000),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: Colors.transparent,
                      inactiveTrackColor: Colors.transparent,
                      trackHeight: 8,
                    ),
                    child: Slider(
                      value: _hsl.hue,
                      max: 360,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      thumbColor: HSLColor.fromAHSL(
                        1,
                        _hsl.hue,
                        1,
                        .5,
                      ).toColor(),
                      semanticFormatterCallback: (value) =>
                          'Tonalità, ${value.round()} gradi',
                      onChanged: (hue) => _select(_hsl.withHue(hue)),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: _component(
                      'Saturazione',
                      _hsl.saturation,
                      (value) => _select(_hsl.withSaturation(value)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _component(
                      'Luminosità',
                      _hsl.lightness,
                      (value) => _select(_hsl.withLightness(value)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _ColorSample(
                    color: current ?? _hsl.toColor().toARGB32(),
                    size: 32,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _controller,
                      decoration: const InputDecoration(
                        labelText: 'Colore esadecimale',
                        hintText: '#78E5BF',
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (value) => _parse(value ?? '') == null
                          ? 'Inserisci sei cifre esadecimali.'
                          : null,
                      onChanged: (input) => setState(() {
                        if (_parse(input) case final color?) {
                          _hsl = HSLColor.fromColor(Color(color));
                        }
                      }),
                      onFieldSubmitted: (_) => _apply(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Colori salvati · ${_saved.length}/$_limit',
                style: theme.textTheme.titleSmall,
              ),
              if (_saved.isNotEmpty)
                Wrap(
                  spacing: 6,
                  children: [
                    for (final color in _saved)
                      InputChip(
                        avatar: _ColorSample(color: color, size: 16),
                        label: Text(_format(color)),
                        selected: color == current,
                        showCheckmark: false,
                        onPressed: () => _select(
                          HSLColor.fromColor(Color(color)),
                          exact: color,
                        ),
                        onDeleted: () {
                          setState(() => _saved.remove(color));
                          _saveColors();
                        },
                        deleteButtonTooltipMessage: 'Rimuovi ${_format(color)}',
                      ),
                  ],
                ),
              if (full)
                Text(
                  'Rimuovi un colore per salvarne un altro.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: full || current == null || _saved.contains(current)
                      ? null
                      : () {
                          setState(() => _saved.add(current));
                          _saveColors();
                        },
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Salva colore'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        FilledButton(onPressed: _apply, child: const Text('Applica')),
      ],
    );
  }

  Widget _component(String label, double value, ValueChanged<double> change) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label · ${(value * 100).round()}%'),
          Slider(
            value: value,
            semanticFormatterCallback: (point) =>
                '$label, ${(point * 100).round()} per cento',
            onChanged: change,
          ),
        ],
      );
}

class _ColorPlane extends StatelessWidget {
  const _ColorPlane({required this.color, required this.onChanged});

  final HSLColor color;
  final void Function(double saturation, double lightness) onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 132,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        void select(Offset position) => onChanged(
          (position.dx / width).clamp(0.0, 1.0),
          (1 - position.dy / height).clamp(0.0, 1.0),
        );

        return GestureDetector(
          key: const ValueKey('hsl-plane'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => select(details.localPosition),
          onPanStart: (details) => select(details.localPosition),
          onPanUpdate: (details) => select(details.localPosition),
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xff808080),
                        HSLColor.fromAHSL(1, color.hue, 1, .5).toColor(),
                      ],
                    ),
                  ),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white,
                          Color(0x00ffffff),
                          Color(0x00000000),
                          Colors.black,
                        ],
                        stops: [0, .5, .5, 1],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: width * color.saturation - 9,
                top: height * (1 - color.lightness) - 9,
                child: IgnorePointer(
                  child: _ColorSample(
                    color: color.toColor().toARGB32(),
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _ColorSample extends StatelessWidget {
  const _ColorSample({required this.color, required this.size});

  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Color(color),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 1.5),
      boxShadow: const [BoxShadow(color: Colors.black87, spreadRadius: 1)],
    ),
  );
}
