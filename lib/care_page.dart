// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:url_launcher/url_launcher.dart';

import 'care_data.dart';
import 'care_foods.dart';
import 'glucose.dart';
import 'glucose_curves.dart';
import 'meal_context.dart';
import 'meal_recognition.dart';
import 'nutrition_label.dart';

part 'care_meal_editor.dart';
part 'care_profile_editor.dart';
part 'meal_context_sheet.dart';
part 'care_label_editor.dart';
part 'care_favorite_picker.dart';

const _eventKinds = {
  'meal': ('Pasto', Icons.restaurant_outlined),
  'insulin': ('Insulina', Icons.vaccines_outlined),
  'activity': ('Attività', Icons.directions_walk_outlined),
  'symptom': ('Sintomo', Icons.favorite_border_rounded),
  'note': ('Nota', Icons.notes_rounded),
  'glucose': ('Glicemia manuale', Icons.water_drop_outlined),
};

const _therapyMethods = {
  'pen': 'Penne',
  'pump': 'Microinfusore',
  'other': 'Altro',
};

String _quantity(double value) =>
    (value == value.roundToDouble()
            ? value.toStringAsFixed(0)
            : value.toStringAsFixed(1))
        .replaceAll('.', ',');

double? _parseQuantity(String value) {
  final parsed = double.tryParse(value.trim().replaceAll(',', '.'));
  return parsed?.isFinite == true ? parsed : null;
}

String _readableDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatFullDate(date.toLocal());

String _readableTime(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(date.toLocal()),
      alwaysUse24HourFormat: true,
    );

Future<DateTime?> _pickDate(
  BuildContext context,
  DateTime current, {
  bool time = true,
}) async {
  final now = DateTime.now();
  final day = await showDatePicker(
    context: context,
    firstDate: DateTime(now.year - 20),
    lastDate: now,
    initialDate: current.toLocal().isAfter(now) ? now : current.toLocal(),
  );
  if (day == null || !context.mounted) return null;
  if (!time) return day;
  final hour = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(current.toLocal()),
  );
  if (hour == null || !context.mounted) return null;
  return DateTime(day.year, day.month, day.day, hour.hour, hour.minute);
}

class CarePage extends StatefulWidget {
  const CarePage({
    super.key,
    required this.store,
    required this.backend,
    this.initialTab = 0,
    this.addMeal = false,
    this.onVisitEvent,
  });

  final CareStore store;
  final Uri? backend;
  final int initialTab;
  final bool addMeal;
  final ValueChanged<CareEvent>? onVisitEvent;

  @override
  State<CarePage> createState() => _CarePageState();
}

class _CarePageState extends State<CarePage> {
  late int _tab = widget.initialTab;
  String? _kind;
  int _shown = 36;
  bool _mealOpened = false;

  @override
  void didUpdateWidget(covariant CarePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) _tab = widget.initialTab;
    if (!widget.addMeal) _mealOpened = false;
  }

  Future<void> _write(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Salvataggio non riuscito. Riprova.')),
      );
    }
  }

  Future<void> _editMeal({CareEvent? event, CareRecipe? recipe}) async {
    final result = await Navigator.of(context).push<_MealResult>(
      MaterialPageRoute(
        builder: (_) =>
            _MealEditor(backend: widget.backend, event: event, recipe: recipe),
      ),
    );
    if (result == null || !mounted) return;
    final savedRecipe = result.recipe;
    await _write(
      () => savedRecipe == null
          ? widget.store.putEvent(result.event)
          : widget.store.putMealWithRecipe(result.event, savedRecipe),
    );
  }

  Future<void> _recipeEditor({CareRecipe? recipe}) async {
    final updated = await showDialog<CareRecipe>(
      context: context,
      builder: (_) => _RecipeDialog(recipe: recipe),
    );
    if (updated != null && mounted) {
      await _write(() => widget.store.putRecipe(updated));
    }
  }

  Future<void> _editEvent({CareEvent? event}) async {
    if (event?.kind == 'meal') {
      await _editMeal(event: event);
      return;
    }
    final result = await Navigator.of(context).push<CareEvent>(
      MaterialPageRoute(builder: (_) => _EventEditor(event: event)),
    );
    if (result != null && mounted) {
      await _write(() => widget.store.putEvent(result));
    }
  }

  Future<void> _editProfile({TherapyProfile? profile}) async {
    final result = await Navigator.of(context).push<TherapyProfile>(
      MaterialPageRoute(builder: (_) => _ProfileEditor(profile: profile)),
    );
    if (result != null && mounted) {
      await _write(() => widget.store.putProfile(result));
    }
  }

  Future<void> _delete(String name, Future<void> Function() action) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminare questa voce?'),
        content: Text(name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) await _write(action);
  }

  Widget _diary(BuildContext context) {
    final theme = Theme.of(context);
    final events =
        widget.store.events
            .where((event) => _kind == null || event.kind == _kind)
            .toList()
          ..sort((a, b) => b.at.compareTo(a.at));
    final visible = events.take(_shown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _editMeal(),
              icon: const Icon(Icons.add),
              label: const Text('Aggiungi pasto'),
            ),
            OutlinedButton.icon(
              onPressed: () => _editEvent(),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Registra evento'),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text('Cronologia', style: theme.textTheme.titleLarge),
        const SizedBox(height: 10),
        if (widget.store.events.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 2,
            children: [
              ChoiceChip(
                label: const Text('Tutto'),
                selected: _kind == null,
                onSelected: (_) => setState(() {
                  _kind = null;
                  _shown = 36;
                }),
              ),
              for (final kind in _eventKinds.keys.where(
                (kind) =>
                    widget.store.events.any((event) => event.kind == kind),
              ))
                ChoiceChip(
                  label: Text(_eventKinds[kind]!.$1),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() {
                    _kind = kind;
                    _shown = 36;
                  }),
                ),
            ],
          ),
        if (visible.isEmpty)
          _CarePanel(
            child: ListTile(
              leading: const Icon(Icons.event_note_outlined),
              title: Text(
                _kind == null ? 'Diario vuoto' : 'Nessuna voce di questo tipo',
              ),
              subtitle: _kind == null
                  ? const Text(
                      'Aggiungi un pasto o registra un evento da affiancare alle rilevazioni.',
                    )
                  : null,
            ),
          ),
        for (var index = 0; index < visible.length; index++) ...[
          if (index == 0 ||
              !DateUtils.isSameDay(
                visible[index - 1].at.toLocal(),
                visible[index].at.toLocal(),
              ))
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 3),
              child: Text(
                _readableDate(context, visible[index].at),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          _eventRow(context, visible[index]),
        ],
        if (visible.length < events.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _shown += 36),
              child: const Text('Mostra altre voci'),
            ),
          ),
      ],
    );
  }

  Widget _recipes() {
    final recipes = [...widget.store.recipes]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (recipes.isEmpty)
          const Text(
            'Salva peso totale e carboidrati di una ricetta per calcolare la porzione al prossimo pasto.',
          ),
        for (final recipe in recipes)
          _CareRow(
            icon: Icons.menu_book_outlined,
            title: recipe.name,
            subtitle:
                '${_quantity(recipe.totalWeight)} g di ricetta · ${_quantity(recipe.totalCarbs)} g carboidrati totali',
            onTap: () => _editMeal(recipe: recipe),
            actions: {
              'Usa nel diario': () => _editMeal(recipe: recipe),
              'Modifica': () => _recipeEditor(recipe: recipe),
              'Elimina': () => _delete(
                recipe.name,
                () => widget.store.removeRecipe(recipe.id),
              ),
            },
          ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => _recipeEditor(),
            icon: const Icon(Icons.add),
            label: const Text('Nuova ricetta'),
          ),
        ),
      ],
    );
  }

  Widget _eventRow(BuildContext context, CareEvent event) {
    final kind = _eventKinds[event.kind] ?? _eventKinds['note']!;
    final detail = [
      _readableTime(context, event.at),
      kind.$1,
      if (event.manualMgDl case final value?) '$value mg/dL',
      if (event.insulinUnits case final units?)
        '${_quantity(units)} U registrate',
      if (event.kind == 'meal')
        if (event.carbs case final carbs?)
          '${_quantity(carbs)} g carboidrati${event.estimated ? ' · stima' : ''}'
        else
          'Carboidrati non registrati',
    ].join(' · ');
    return _CareRow(
      icon: kind.$2,
      title: event.label,
      subtitle: event.note.isEmpty ? detail : '$detail\n${event.note}',
      onTap: () => _editEvent(event: event),
      actions: {
        if (widget.onVisitEvent case final onVisit?)
          'Porta alla visita': () => onVisit(event),
        'Modifica': () => _editEvent(event: event),
        'Elimina': () =>
            _delete(event.label, () => widget.store.removeEvent(event.id)),
      },
    );
  }

  Widget _profiles(BuildContext context) {
    final theme = Theme.of(context);
    final profiles = [...widget.store.profiles]
      ..sort((a, b) {
        final date = b.effectiveAt.compareTo(a.effectiveAt);
        return date == 0 ? b.id.compareTo(a.id) : date;
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Registra la terapia in uso e la data di ogni modifica. Il report usa il profilo valido nel periodo osservato.',
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => _editProfile(),
            icon: const Icon(Icons.add),
            label: Text(
              profiles.isEmpty ? 'Aggiungi profilo' : 'Registra nuova terapia',
            ),
          ),
        ),
        const SizedBox(height: 26),
        Text('Storico della terapia', style: theme.textTheme.titleLarge),
        const SizedBox(height: 10),
        if (profiles.isEmpty)
          const _CarePanel(
            child: ListTile(
              leading: Icon(Icons.medical_information_outlined),
              title: Text('Nessuna terapia registrata'),
            ),
          ),
        for (final profile in profiles)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _CarePanel(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 4, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dal ${_readableDate(context, profile.effectiveAt)}',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _therapyMethods[profile.method] ?? 'Altro',
                            style: theme.textTheme.titleMedium,
                          ),
                          if (profile.insulin.isNotEmpty) Text(profile.insulin),
                          if (profile.basal.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(profile.basal),
                          ],
                          if (profile.details.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(profile.details),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Azioni per il profilo',
                      onSelected: (action) {
                        if (action == 'edit') {
                          _editProfile(profile: profile);
                        } else {
                          _delete(
                            'Terapia del ${_readableDate(context, profile.effectiveAt)}',
                            () => widget.store.removeProfile(profile.id),
                          );
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Modifica')),
                        PopupMenuItem(value: 'delete', child: Text('Elimina')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final theme = Theme.of(context);
      if (widget.addMeal &&
          !_mealOpened &&
          widget.store.ready &&
          widget.store.error == null) {
        _mealOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_editMeal());
        });
      }
      return SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        for (final (index, label) in [
                          'Diario',
                          'Terapia',
                          'Ricette',
                        ].indexed)
                          ChoiceChip(
                            label: Text(label),
                            selected: _tab == index,
                            onSelected: (_) => setState(() => _tab = index),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (widget.store.error case final error?)
                      _CarePanel(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(error),
                        ),
                      )
                    else if (!widget.store.ready)
                      const Center(child: CircularProgressIndicator())
                    else ...[
                      Text(switch (_tab) {
                        1 => 'Profilo terapeutico',
                        2 => 'Ricette personali',
                        _ => 'Diario',
                      }, style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 14),
                      switch (_tab) {
                        1 => _profiles(context),
                        2 => _recipes(),
                        _ => _diary(context),
                      },
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _CarePanel extends StatelessWidget {
  const _CarePanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: child,
    );
  }
}

class _CareRow extends StatelessWidget {
  const _CareRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Map<String, VoidCallback> actions;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        contentPadding: const EdgeInsets.only(left: 2),
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle, maxLines: 5, overflow: TextOverflow.ellipsis),
        onTap: onTap,
        trailing: PopupMenuButton<String>(
          tooltip: 'Azioni',
          onSelected: (value) => actions[value]?.call(),
          itemBuilder: (_) => [
            for (final label in actions.keys)
              PopupMenuItem(value: label, child: Text(label)),
          ],
        ),
      ),
      const Divider(height: 1),
    ],
  );
}

class _CareEditor extends StatelessWidget {
  const _CareEditor({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _EventEditor extends StatefulWidget {
  const _EventEditor({this.event});
  final CareEvent? event;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.event?.label);
  late final _note = TextEditingController(text: widget.event?.note);
  late final _glucose = TextEditingController(
    text: widget.event?.manualMgDl?.toString(),
  );
  late final _insulin = TextEditingController(
    text: widget.event?.insulinUnits == null
        ? null
        : _quantity(widget.event!.insulinUnits!),
  );
  late String _kind = widget.event?.kind ?? 'note';
  late DateTime _at = widget.event?.at ?? DateTime.now();

  @override
  void dispose() {
    _label.dispose();
    _glucose.dispose();
    _insulin.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _CareEditor(
    title: widget.event == null ? 'Registra evento' : 'Modifica evento',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Tipo di evento'),
              isExpanded: true,
              items: [
                for (final entry in _eventKinds.entries)
                  if (entry.key != 'meal')
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value.$1),
                    ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _kind = value);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _label,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: switch (_kind) {
                  'insulin' => 'Nome dell’insulina',
                  'activity' => 'Attività svolta',
                  'symptom' => 'Sintomo osservato',
                  'glucose' => 'Descrizione della misura',
                  _ => 'Titolo',
                },
              ),
              validator: (value) => value?.trim().isNotEmpty == true
                  ? null
                  : 'Inserisci un titolo.',
            ),
            if (_kind == 'glucose')
              TextFormField(
                controller: _glucose,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Glicemia misurata (mg/dL)',
                ),
                validator: (value) {
                  if (value?.trim().isEmpty ?? true) return null;
                  final reading = int.tryParse(value!.trim());
                  return reading != null && reading > 0 && reading <= 1000
                      ? null
                      : 'Inserisci un valore numerico valido in mg/dL.';
                },
              ),
            if (_kind == 'insulin')
              TextFormField(
                controller: _insulin,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Unità già somministrate (facoltativo)',
                ),
                validator: (value) {
                  if (value?.trim().isEmpty ?? true) return null;
                  final units = _parseQuantity(value!);
                  return units != null && units > 0
                      ? null
                      : 'Inserisci un numero positivo.';
                },
              ),
            TextFormField(
              controller: _note,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Nota facoltativa'),
            ),
            _DateButton(
              date: _at,
              onChanged: (date) => setState(() => _at = date),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop(
                    context,
                    CareEvent(
                      id: widget.event?.id ?? newCareId(),
                      at: _at,
                      kind: _kind,
                      label: _label.text.trim(),
                      manualMgDl: _kind == 'glucose'
                          ? int.tryParse(_glucose.text.trim())
                          : null,
                      insulinUnits: _kind == 'insulin'
                          ? _parseQuantity(_insulin.text)
                          : null,
                      note: _note.text.trim(),
                    ),
                  );
                },
                child: const Text('Salva evento'),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _DateButton extends StatelessWidget {
  const _DateButton({required this.date, required this.onChanged});
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton.icon(
      onPressed: () async {
        final updated = await _pickDate(context, date);
        if (updated != null && context.mounted) onChanged(updated);
      },
      icon: const Icon(Icons.calendar_today_outlined, size: 18),
      label: Text(
        '${_readableDate(context, date)} · ${_readableTime(context, date)}',
      ),
    ),
  );
}
