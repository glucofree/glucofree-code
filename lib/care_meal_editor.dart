// SPDX-License-Identifier: GPL-3.0-only

part of 'care_page.dart';

const _maxPhotoBytes = 2 * 1024 * 1024;

Uint8List _mealPhotoForUpload(Uint8List original) {
  final decoded = img.decodeImage(original);
  if (decoded == null) return Uint8List(0);
  if (decoded.width * decoded.height > 25000000) {
    throw const FormatException('La foto è troppo grande.');
  }
  final oriented = img.bakeOrientation(decoded);
  final largest = oriented.width > oriented.height
      ? oriented.width
      : oriented.height;
  final resized = largest <= 1280
      ? oriented
      : img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? 1280 : null,
          height: oriented.height > oriented.width ? 1280 : null,
          interpolation: img.Interpolation.average,
        );
  final clean = img.Image.fromBytes(
    width: resized.width,
    height: resized.height,
    numChannels: 3,
    bytes: resized.getBytes(order: img.ChannelOrder.rgb).buffer,
    order: img.ChannelOrder.rgb,
  );
  final jpeg = img.encodeJpg(clean, quality: 80);
  if (jpeg.length > _maxPhotoBytes) {
    throw const FormatException('La foto supera il limite di 2 MiB.');
  }
  return jpeg;
}

Future<Uint8List> _decodePhonePhoto(Uint8List original) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(original);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      if (width <= 1280 && height <= 1280) return const ui.TargetImageSize();
      return width >= height
          ? const ui.TargetImageSize(width: 1280)
          : const ui.TargetImageSize(height: 1280);
    },
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw const FormatException('Foto non leggibile.');
      return await compute(
        _mealPhotoForUpload,
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

class _MealResult {
  const _MealResult(this.event, this.recipe);
  final CareEvent event;
  final CareRecipe? recipe;
}

enum QuickCarbsAction { label, favorites }

/// A calculator that keeps its draft in memory until the user saves it.
class QuickCarbsPage extends StatelessWidget {
  const QuickCarbsPage({
    super.key,
    required this.backend,
    required this.saveMeal,
    this.loadMealContext,
    this.unit = GlucoseUnit.mgDl,
    this.store,
    this.action,
    this.onActionConsumed,
  });

  final Uri? backend;
  final Future<void> Function(CareEvent event) saveMeal;
  final LoadMealContext? loadMealContext;
  final GlucoseUnit unit;
  final CareStore? store;
  final (QuickCarbsAction, int)? action;
  final VoidCallback? onActionConsumed;

  @override
  Widget build(BuildContext context) => _MealEditor(
    backend: backend,
    quickSave: saveMeal,
    loadMealContext: loadMealContext,
    unit: unit,
    store: store,
    action: action,
    onActionConsumed: onActionConsumed,
  );
}

class _MealEditor extends StatefulWidget {
  const _MealEditor({
    required this.backend,
    this.event,
    this.recipe,
    this.quickSave,
    this.loadMealContext,
    this.unit = GlucoseUnit.mgDl,
    this.store,
    this.action,
    this.onActionConsumed,
  });
  final Uri? backend;
  final Future<void> Function(CareEvent event)? quickSave;
  final LoadMealContext? loadMealContext;
  final GlucoseUnit unit;
  final CareStore? store;
  final (QuickCarbsAction, int)? action;
  final VoidCallback? onActionConsumed;
  final CareEvent? event;
  final CareRecipe? recipe;

  @override
  State<_MealEditor> createState() => _MealEditorState();
}

class _MealEditorState extends State<_MealEditor> {
  final _form = GlobalKey<FormState>();
  final _picker = ImagePicker();
  final _photoNote = TextEditingController();
  late final _name = TextEditingController(
    text: widget.event?.label ?? widget.recipe?.name,
  );
  late final _note = TextEditingController(text: widget.event?.note);
  late final _manual = TextEditingController(
    text: widget.event?.mealItems.isEmpty == true && widget.event?.carbs != null
        ? _quantity(widget.event!.carbs!)
        : null,
  );
  late final _items = <CareMealItem>[
    ...?widget.event?.mealItems,
    if (widget.recipe case final recipe?)
      CareMealItem(
        name: recipe.name,
        carbsPer100g: 100 * recipe.totalCarbs / recipe.totalWeight,
        source: 'Ricetta personale',
      ),
  ];
  late DateTime _at = widget.event?.at ?? DateTime.now();
  Uint8List? _photo;
  bool _picking = false;
  bool _recognizing = false;
  bool _connecting = false;
  http.Client? _recognitionClient;
  bool _saveRecipe = false;
  final _recipeWeight = TextEditingController();
  final _recipePortions = TextEditingController();
  final _eatenWeight = TextEditingController();
  String? _photoError;
  String? _question;
  bool _manualChanged = false;
  bool _quickSaving = false;
  bool _quickSaved = false;
  String? _favoriteName;
  bool get _quick => widget.quickSave != null;

  bool get _hasEndpoint =>
      widget.backend?.scheme == 'https' ||
      (widget.backend?.scheme == 'http' &&
          const ['localhost', '127.0.0.1'].contains(widget.backend?.host));

  int get _complete => _items
      .where((item) => item.grams != null && item.carbsPer100g != null)
      .length;

  double get _subtotal => _items.fold(
    0.0,
    (sum, item) => sum + (item.grams ?? 0) * (item.carbsPer100g ?? 0) / 100,
  );

  double? get _total {
    if (_manual.text.trim().isNotEmpty) return _parseQuantity(_manual.text);
    return _items.isNotEmpty && _complete == _items.length ? _subtotal : null;
  }

  @override
  void initState() {
    super.initState();
    _scheduleAction();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_restorePhoto());
    }
  }

  @override
  void didUpdateWidget(covariant _MealEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.action != oldWidget.action) _scheduleAction();
  }

  void _scheduleAction() {
    final action = widget.action;
    if (action == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.action != action) return;
      widget.onActionConsumed?.call();
      switch (action.$1) {
        case QuickCarbsAction.label:
          unawaited(_openLabel());
        case QuickCarbsAction.favorites:
          unawaited(_openFavorites());
      }
    });
  }

  @override
  void dispose() {
    _recognitionClient?.close();
    _name.dispose();
    _note.dispose();
    _photoNote.dispose();
    _manual.dispose();
    _recipeWeight.dispose();
    _recipePortions.dispose();
    _eatenWeight.dispose();
    super.dispose();
  }

  Future<void> _restorePhoto() async {
    try {
      final result = await _picker.retrieveLostData();
      final file = result.files?.firstOrNull;
      if (mounted && !_picking && _photo == null && file != null) {
        await _loadPhoto(file);
      }
    } catch (_) {
      // The manual meal form remains available if Android cannot restore the photo.
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking || _recognizing) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _picking = true;
      _photoError = null;
    });
    try {
      final photo = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 86,
        requestFullMetadata: false,
      );
      if (photo != null && mounted) {
        final loaded = await _loadPhoto(photo);
        if (loaded && mounted && _quick) await _recognize();
      }
    } catch (_) {
      if (mounted) setState(() => _photoError = 'Impossibile aprire la foto.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<bool> _loadPhoto(XFile file) async {
    if (_photo != null && mounted) setState(() => _photo = null);
    try {
      if (await file.length() > 15 * 1024 * 1024) {
        throw const FormatException('Scegli una foto più piccola.');
      }
      final bytes = await file.readAsBytes();
      var cleaned = await compute(_mealPhotoForUpload, bytes);
      if (cleaned.isEmpty) cleaned = await _decodePhonePhoto(bytes);
      if (cleaned.isEmpty) {
        throw const FormatException(
          'Foto non leggibile. Prova con un JPEG o un PNG.',
        );
      }
      if (mounted) {
        setState(() {
          _photo = cleaned;
          _question = null;
          _photoError = null;
        });
      }
      return mounted;
    } on FormatException catch (error) {
      if (mounted) setState(() => _photoError = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _photoError = 'Foto non leggibile. Prova con un JPEG o un PNG.',
        );
      }
    }
    return false;
  }

  Future<void> _recognize() async {
    final photo = _photo;
    if (photo == null || !_hasEndpoint || _recognizing) return;
    final proceed = _quick
        ? true
        : await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Inviare la foto del pasto?'),
              content: const Text(
                'Cloudflare elaborerà la foto. Fino a quattro alimenti riconosciuti vengono confrontati con Open Food Facts e USDA FoodData Central; se i dati non bastano, l’app fornisce comunque una stima. La foto non viene inviata a questi archivi. Controlla che non mostri persone o documenti.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Invia e analizza'),
                ),
              ],
            ),
          );
    if (!mounted || proceed != true || _recognizing) return;

    final client = http.Client();
    _recognitionClient = client;
    setState(() {
      _recognizing = true;
      _connecting = true;
      _photoError = null;
      _question = null;
    });
    try {
      final payload = await recognizeMealPhoto(
        backend: widget.backend!,
        client: client,
        photo: photo,
        note: _photoNote.text,
        onAnalyzing: () {
          if (mounted) setState(() => _connecting = false);
        },
      );
      if (!mounted) return;
      final items = <CareMealItem>[];
      for (final item in (payload['items'] as List).take(12)) {
        if (item is! Map<String, dynamic> || item['name'] is! String) continue;
        final name = (item['name'] as String).trim();
        if (name.isEmpty || name.length > 100) continue;
        final grams = item['grams'];
        final food = findMealFood(name);
        final externalSources = (item['sources'] as List? ?? const [])
            .whereType<Map>()
            .map((source) => Map<String, Object?>.from(source))
            .toList();
        final sources = [
          if (food != null)
            <String, Object?>{
              'name': food.source,
              'url': food.sourceUrl.toString(),
              'carbsPer100g': food.carbsPer100g,
            },
          ...externalSources,
        ];
        final verification = item['nutritionVerification'] is String
            ? item['nutritionVerification'] as String
            : '';
        final externalCarbs = item['carbsPer100g'];
        var checked = verification;
        double? carbs =
            externalCarbs is num &&
                externalCarbs.isFinite &&
                externalCarbs >= 0 &&
                externalCarbs <= 100
            ? externalCarbs.toDouble()
            : null;
        if (verification != 'conflict' && food != null && carbs != null) {
          final externalValue = carbs;
          final delta = (externalValue - food.carbsPer100g).abs();
          if (delta <= (externalValue * 0.15).clamp(2, 100)) {
            carbs = (externalValue + food.carbsPer100g) / 2;
            checked = 'concordant';
          } else {
            checked = 'conflict';
          }
        } else if (carbs == null && food != null) {
          carbs = food.carbsPer100g;
          checked = 'single_source';
        }
        carbs ??= 20;
        if (checked.isEmpty) checked = 'estimated';
        final gramsValue =
            grams is num && grams.isFinite && grams > 0 && grams <= 3000
            ? grams.toDouble()
            : 100.0;
        items.add(
          CareMealItem(
            name: name,
            grams: gramsValue,
            carbsPer100g: carbs,
            source: food?.source ?? '',
            sources: sources,
            nutritionVerification: checked,
            estimated: checked != 'concordant',
            portionUnit: item['portionUnit'] == 'ml' ? 'ml' : 'g',
          ),
        );
      }
      final question = payload['question'];
      setState(() {
        _question = question is String && question.length <= 240
            ? question
            : null;
        if (items.isNotEmpty) {
          if (_quick) {
            _favoriteName = null;
            _items.clear();
            _quickSaved = false;
          } else {
            _items.removeWhere((item) => item.estimated);
          }
          _items.addAll(items);
          if (_name.text.trim().isEmpty) _name.text = items.first.name;
        } else {
          _photoError = 'La foto non ha fornito alimenti riconoscibili. Puoi descrivere il piatto o inserirlo a mano.';
        }
      });
    } on MealRecognitionError catch (error) {
      if (mounted) setState(() => _photoError = error.message);
    } finally {
      if (_recognitionClient == client) {
        client.close();
        _recognitionClient = null;
      }
      if (mounted) {
        setState(() {
          _recognizing = false;
          _connecting = false;
        });
      }
    }
  }

  Future<void> _editFood([int? index]) async {
    final item = await showDialog<CareMealItem>(
      context: context,
      builder: (_) => _FoodDialog(item: index == null ? null : _items[index]),
    );
    if (item == null || !mounted) return;
    setState(() {
      if (index == null) {
        _items.add(item);
      } else {
        _items[index] = item;
      }
      if (_name.text.trim().isEmpty) _name.text = item.name;
    });
  }

  void _setRecipeWeight(String value) {
    final old = _items.first;
    final grams = _parseQuantity(value);
    setState(
      () => _items[0] = CareMealItem(
        name: old.name,
        grams: grams != null && grams > 0 && grams <= widget.recipe!.totalWeight
            ? grams
            : null,
        carbsPer100g: old.carbsPer100g,
        source: old.source,
      ),
    );
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final total = _total;
    final recipe = _saveRecipe && total != null
        ? CareRecipe(
            id: newCareId(),
            name: _name.text.trim(),
            totalWeight: _parseQuantity(_recipeWeight.text)!,
            totalCarbs: total,
            portions: int.tryParse(_recipePortions.text.trim()),
          )
        : null;
    final hasManualTotal = _manual.text.trim().isNotEmpty;
    Navigator.pop(
      context,
      _MealResult(
        CareEvent(
          id: widget.event?.id ?? newCareId(),
          at: _at,
          kind: 'meal',
          label: _name.text.trim(),
          note: _note.text.trim(),
          carbs: total,
          estimated:
              total != null &&
              (hasManualTotal
                  ? !_manualChanged && widget.event?.estimated == true
                  : _items.any((item) => item.estimated)),
          mealItems: _items.toList(),
          manualCarbs: hasManualTotal,
        ),
        recipe,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _total;
    if (_quick) return _buildQuick(context, theme);
    final showRecipe =
        total != null &&
        widget.recipe == null &&
        _items.every((item) => item.portionUnit == 'g');
    return _CareEditor(
      title: widget.event == null ? 'Aggiungi pasto' : 'Modifica pasto',
      children: [
        if (widget.recipe == null && widget.event == null) ...[
          _photoPanel(theme),
          const SizedBox(height: 22),
        ],
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Nome del pasto'),
                validator: (value) => value?.trim().isNotEmpty == true
                    ? null
                    : 'Inserisci un nome.',
              ),
              if (widget.recipe != null) ...[
                Text(
                  'Ricetta intera · ${_quantity(widget.recipe!.totalWeight)} g · ${_quantity(widget.recipe!.totalCarbs)} g carboidrati',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                if (_items.isNotEmpty)
                  TextFormField(
                    controller: _eatenWeight,
                    decoration: const InputDecoration(
                      labelText: 'Peso mangiato (g)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      if (value?.trim().isEmpty ?? true) return null;
                      final grams = _parseQuantity(value!);
                      return grams != null &&
                              grams > 0 &&
                              grams <= widget.recipe!.totalWeight
                          ? null
                          : 'Usa un peso fino al totale della ricetta.';
                    },
                    onChanged: _setRecipeWeight,
                  ),
                if (widget.recipe!.portions case final portions?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () {
                        final weight = _quantity(
                          widget.recipe!.totalWeight / portions,
                        );
                        _eatenWeight.text = weight;
                        _setRecipeWeight(weight);
                      },
                      child: Text('Usa 1 di $portions porzioni'),
                    ),
                  ),
                const SizedBox(height: 12),
              ] else ...[
                Text('Alimenti e porzioni', style: theme.textTheme.titleLarge),
                if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Aggiungi gli alimenti o registra direttamente i carboidrati totali.',
                    ),
                  ),
                for (var index = 0; index < _items.length; index++)
                  _foodRow(index),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _recognizing || _items.length >= 24
                        ? null
                        : () => _editFood(),
                    icon: const Icon(Icons.add),
                    label: const Text('Aggiungi alimento'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _manual,
                decoration: const InputDecoration(
                  labelText: 'Totale manuale (g di carboidrati)',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() => _manualChanged = true),
                validator: (value) {
                  if (value?.trim().isEmpty ?? true) return null;
                  final carbs = _parseQuantity(value!);
                  return carbs != null && carbs >= 0 && carbs <= 3000
                      ? null
                      : 'Inserisci un valore da 0 a 3000.';
                },
              ),
              const SizedBox(height: 12),
              _CarePanel(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Carboidrati del pasto',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        total == null
                            ? 'Totale non disponibile'
                            : '${_quantity(total)} g',
                        style: theme.textTheme.titleLarge,
                      ),
                      if (_items.isNotEmpty && total == null)
                        Text(
                          'Completa peso e carboidrati per 100 g di ogni alimento. Puoi anche salvare il pasto senza totale.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      if (_manual.text.trim().isNotEmpty && _items.isNotEmpty)
                        const Text(
                          'Il totale manuale è quello che verrà salvato.',
                        ),
                      if (total != null &&
                          _manual.text.isEmpty &&
                          _items.any((item) => item.estimated))
                        const Text(
                          'Stima. Verifica peso e valori prima di salvare.',
                        ),
                    ],
                  ),
                ),
              ),
              if (showRecipe) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Salva anche come ricetta'),
                  subtitle: const Text(
                    'Il totale deve riferirsi all’intera ricetta.',
                  ),
                  value: _saveRecipe,
                  onChanged: (value) => setState(() {
                    _saveRecipe = value ?? false;
                    final weights = _items.map((item) => item.grams);
                    if (_saveRecipe &&
                        _recipeWeight.text.isEmpty &&
                        weights.isNotEmpty &&
                        weights.every((grams) => grams != null)) {
                      _recipeWeight.text = _quantity(
                        weights.fold(0.0, (a, b) => a + b!),
                      );
                    }
                  }),
                ),
                if (_saveRecipe)
                  TextFormField(
                    controller: _recipeWeight,
                    decoration: const InputDecoration(
                      labelText: 'Peso finale della ricetta (g)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      final weight = _parseQuantity(value ?? '');
                      return weight != null && weight > 0 && total <= weight
                          ? null
                          : 'Il peso deve essere positivo e almeno pari ai carboidrati.';
                    },
                  ),
                if (_saveRecipe)
                  _RecipePortionsField(controller: _recipePortions),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Nota nel diario (facoltativa)',
                ),
              ),
              _DateButton(
                date: _at,
                onChanged: (value) => setState(() => _at = value),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: _recognizing || _picking ? null : _save,
                  child: const Text('Salva pasto'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _recordQuickMeal() async {
    final total = _total;
    if (total == null || _quickSaving || _quickSaved) return;
    setState(() => _quickSaving = true);
    try {
      await widget.quickSave!(
        CareEvent(
          id: newCareId(),
          at: DateTime.now(),
          kind: 'meal',
          label:
              _favoriteName ??
              (_items.length == 1 ? _items.first.name : 'Pasto stimato'),
          carbs: total,
          estimated: _items.any((item) => item.estimated),
          note: _photoNote.text.trim(),
          mealItems: List.of(_items),
        ),
      );
      if (mounted) setState(() => _quickSaved = true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossibile salvare il pasto. Riprova.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _quickSaving = false);
    }
  }

  void _showMealContext() {
    final load = widget.loadMealContext;
    if (load == null || _items.isEmpty) return;
    final food = _items
        .firstWhere((item) => isPizza(item.name), orElse: () => _items.first)
        .name;
    final result = load(food);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _MealContextSheet(food: food, load: result, unit: widget.unit),
    );
  }

  void _resetQuick() {
    _items.clear();
    _photo = null;
    _photoNote.clear();
    _photoError = null;
    _question = null;
    _favoriteName = null;
    _quickSaved = false;
  }

  Future<void> _openLabel() async {
    if (_recognizing ||
        _picking ||
        _quickSaving ||
        (_items.length >= 24 && !_quickSaved)) {
      return;
    }
    final item = await showDialog<CareMealItem>(
      context: context,
      builder: (context) => const _LabelEditor(),
    );
    if (!mounted || item == null) return;
    setState(() {
      if (_quickSaved) _resetQuick();
      _items.add(item);
    });
  }

  Future<void> _openFavorites() async {
    final store = widget.store;
    if (store == null || _recognizing || _picking || _quickSaving) return;
    final favorite = await showModalBottomSheet<CareFavorite>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _FavoritePicker(
        store: store,
        replaceDraft: _items.isNotEmpty && !_quickSaved,
      ),
    );
    if (favorite == null || !mounted) return;
    setState(() {
      _resetQuick();
      _favoriteName = favorite.name;
      _items.addAll(favorite.items);
    });
  }

  Future<void> _saveFavorite() async {
    final store = widget.store;
    if (store == null || _total == null || _items.isEmpty) return;
    final items = List<CareMealItem>.of(_items);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _FavoriteName(
        initialName:
            _favoriteName ?? (items.length == 1 ? items.first.name : ''),
      ),
    );
    if (!mounted || name == null) return;
    Object details(CareMealItem row) => (
      row.name,
      row.grams,
      row.portionUnit,
      row.carbsPer100g,
      row.source,
      row.estimated,
    );
    final current = items.map(details).toList();
    final identical = store.favorites.any(
      (favorite) =>
          favorite.name.toLowerCase() == name.toLowerCase() &&
          listEquals(favorite.items.map(details).toList(), current),
    );
    if (identical) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Porzione già nei preferiti.')),
      );
      return;
    }
    try {
      await store.putFavorite(
        CareFavorite(id: newCareId(), name: name, items: items),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Porzione aggiunta ai preferiti.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossibile salvare il preferito.')),
        );
      }
    }
  }

  Widget _buildQuick(BuildContext context, ThemeData theme) {
    final busy = _picking || _recognizing || _quickSaving;
    final total = _total;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Calcolo rapido', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                const Text(
                  'Stima i carboidrati del piatto. Il salvataggio nel diario è facoltativo.',
                ),
                if (widget.store != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: busy ? null : _openFavorites,
                      icon: const Icon(Icons.star_outline),
                      label: const Text('Preferiti'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (_items.isNotEmpty && !(_recognizing || _picking)) ...[
                  _CarePanel(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              total != null
                                  ? (_items.any((item) => item.estimated)
                                        ? 'Carboidrati stimati'
                                        : 'Carboidrati calcolati')
                                  : 'Stima parziale',
                            ),
                            Text(
                              total != null || _complete > 0
                                  ? '${_quantity(total ?? _subtotal)} g'
                                  : 'Totale da completare',
                              style: theme.textTheme.headlineLarge?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            if (total == null && _items.isNotEmpty) ...[
                              const Text(
                                'Aggiungi il peso o i carboidrati per 100 g indicati sull’etichetta.',
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => _editFood(
                                        _items.indexWhere(
                                          (item) =>
                                              item.grams == null ||
                                              item.carbsPer100g == null,
                                        ),
                                      ),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Completa alimento'),
                              ),
                            ],
                            if (total != null) ...[
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: busy || _quickSaved
                                    ? null
                                    : _recordQuickMeal,
                                icon: Icon(
                                  _quickSaved
                                      ? Icons.check_rounded
                                      : Icons.bookmark_add_outlined,
                                ),
                                label: Text(
                                  _quickSaved
                                      ? 'Salvato nel diario'
                                      : 'Salva nel diario',
                                ),
                              ),
                            ],
                            if (total != null && widget.store?.ready == true)
                              TextButton.icon(
                                onPressed: busy ? null : _saveFavorite,
                                icon: const Icon(Icons.star_outline),
                                label: const Text('Aggiungi ai preferiti'),
                              ),
                            if (widget.loadMealContext != null)
                              TextButton.icon(
                                onPressed: busy ? null : _showMealContext,
                                icon: const Icon(Icons.history),
                                label: const Text('Pasti simili nel diario'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_hasEndpoint) ...[
                  const Text(
                    'La foto viene elaborata da Cloudflare. Fino a quattro alimenti riconosciuti vengono confrontati con Open Food Facts e USDA FoodData Central; se i dati non bastano, l’app fornisce comunque una stima. Le immagini non vengono inviate a questi archivi.',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (kIsWeb ||
                          defaultTargetPlatform == TargetPlatform.android ||
                          defaultTargetPlatform == TargetPlatform.iOS)
                        FilledButton.icon(
                          onPressed: busy
                              ? null
                              : () => _pick(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('Scatta e analizza'),
                        ),
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => _pick(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Scegli e analizza'),
                      ),
                      if (_photo != null && !busy)
                        TextButton(
                          onPressed: _recognize,
                          child: Text(
                            _photoError == null
                                ? 'Analizza foto'
                                : 'Riprova analisi',
                          ),
                        ),
                    ],
                  ),
                ] else
                  const Text(
                    'Analisi da foto non configurata. Puoi calcolare i carboidrati dagli alimenti o dall’etichetta.',
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: busy || (_items.length >= 24 && !_quickSaved)
                        ? null
                        : _openLabel,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Leggi etichetta'),
                  ),
                ),
                if (_recognizing || _picking) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 6),
                  Text(
                    _connecting
                        ? 'Connessione al servizio foto…'
                        : _recognizing
                        ? 'Analisi del piatto…'
                        : 'Apertura foto…',
                  ),
                ],
                if (_question case final question?) ...[
                  const SizedBox(height: 12),
                  Text(question),
                ],
                if (_photoError case final error?) ...[
                  const SizedBox(height: 12),
                  Text(error, style: TextStyle(color: theme.colorScheme.error)),
                ],
                if (_hasEndpoint) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _photoNote,
                    maxLength: 500,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Dettagli del piatto (facoltativi)',
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                for (var index = 0; index < _items.length; index++)
                  IgnorePointer(
                    ignoring: busy || _quickSaved,
                    child: _foodRow(index),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: busy || _quickSaved || _items.length >= 24
                        ? null
                        : () => _editFood(),
                    icon: const Icon(Icons.add),
                    label: const Text('Aggiungi alimento'),
                  ),
                ),
                if (_items.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: busy ? null : () => setState(_resetQuick),
                      child: const Text('Nuova stima'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _foodRow(int index) {
    final item = _items[index];
    final details = [
      if (item.grams != null && item.carbsPer100g != null)
        'Porzione · ${_quantity(item.grams! * item.carbsPer100g! / 100)} g di carboidrati',
      item.grams == null
          ? 'Porzione da aggiungere'
          : '${_quantity(item.grams!)} ${item.portionUnit} di alimento',
      item.carbsPer100g != null
          ? '${_quantity(item.carbsPer100g!)} g carboidrati / 100 ${item.portionUnit}'
          : 'Carboidrati per 100 ${item.portionUnit} da aggiungere',
      if (item.source.isNotEmpty) 'Fonte · ${item.source}',
      if (item.estimated && item.nutritionVerification == 'conflict')
        'Le fonti discordano · controlla l’etichetta: il valore è una stima',
      if (item.estimated && item.nutritionVerification != 'conflict')
        'Stima · controlla il valore sull’etichetta',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CareRow(
          icon: Icons.restaurant_outlined,
          title: item.name,
          subtitle: details.join('\n'),
          onTap: () => _editFood(index),
          actions: {
            'Correggi': () => _editFood(index),
            'Rimuovi': () => setState(() => _items.removeAt(index)),
          },
        ),
        if (item.sources.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 48, bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 0,
              children: [
                for (final source in item.sources)
                  if (source['name'] is String && source['url'] is String)
                    TextButton(
                      onPressed: () async {
                        final uri = Uri.tryParse(source['url'] as String);
                        if (uri != null &&
                            uri.scheme == 'https' &&
                            const {
                              'world.openfoodfacts.org',
                              'fdc.nal.usda.gov',
                              'developers.cloudflare.com',
                              'www.alimentinutrizione.it',
                            }.contains(uri.host)) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                      child: Text(
                        'Fonte · ${source['name']}'
                        '${source['carbsPer100g'] is num ? ' · ${_quantity((source['carbsPer100g'] as num).toDouble())} g/100 ${item.portionUnit}' : ''}'
                        '${source['estimated'] == true ? ' · stima' : ''}',
                      ),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _photoPanel(ThemeData theme) => _CarePanel(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Analizza una foto', style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text(
            'Inquadra il piatto e aggiungi, se lo conosci, il peso o un dettaglio della porzione.',
          ),
          const SizedBox(height: 10),
          if (_photo case final bytes?) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 165,
                width: double.infinity,
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  semanticLabel: 'Foto del pasto selezionata',
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (kIsWeb ||
                  defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
                OutlinedButton.icon(
                  onPressed: _picking || _recognizing
                      ? null
                      : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Scatta'),
                ),
              OutlinedButton.icon(
                onPressed: _picking || _recognizing
                    ? null
                    : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Scegli foto'),
              ),
              if (_photo != null)
                IconButton(
                  tooltip: 'Rimuovi foto',
                  onPressed: _recognizing
                      ? null
                      : () => setState(() => _photo = null),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          if (_picking) const LinearProgressIndicator(),
          if (_photo != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _photoNote,
              maxLength: 500,
              enabled: !_recognizing,
              decoration: const InputDecoration(
                labelText: 'Dettagli del piatto (facoltativi)',
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: _recognizing || !_hasEndpoint ? null : _recognize,
              icon: _recognizing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search),
              label: Text(
                _connecting
                    ? 'Connessione…'
                    : _recognizing
                    ? 'Analisi in corso…'
                    : 'Analizza foto',
              ),
            ),
            if (!_hasEndpoint)
              const Text(
                'Analisi online non configurata. Puoi proseguire a mano.',
              ),
          ],
          if (_question case final question?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(question, style: theme.textTheme.titleSmall),
            ),
          if (_photoError case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
    ),
  );
}

class _FoodDialog extends StatefulWidget {
  const _FoodDialog({this.item});
  final CareMealItem? item;

  @override
  State<_FoodDialog> createState() => _FoodDialogState();
}

class _FoodDialogState extends State<_FoodDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _grams = TextEditingController(
    text: widget.item?.grams == null ? null : _quantity(widget.item!.grams!),
  );
  late final _carbs = TextEditingController(
    text: widget.item?.carbsPer100g == null
        ? null
        : _quantity(widget.item!.carbsPer100g!),
  );
  late String _portionUnit = widget.item?.portionUnit ?? 'g';
  late String _source = widget.item?.source ?? '';
  late bool _isEstimate = widget.item?.estimated ?? false;

  @override
  void dispose() {
    _name.dispose();
    _grams.dispose();
    _carbs.dispose();
    super.dispose();
  }

  String? _validateAmount(String? value, double max, {bool allowZero = false}) {
    if (value?.trim().isEmpty ?? true) return null;
    final amount = _parseQuantity(value!);
    return amount != null &&
            (allowZero ? amount >= 0 : amount > 0) &&
            amount <= max
        ? null
        : 'Inserisci un valore valido.';
  }

  Future<void> _chooseFood() async {
    final food = await showSearch<MealFood?>(
      context: context,
      delegate: _FoodSearch(_name.text),
    );
    if (food == null || !mounted) return;
    setState(() {
      _name.text = food.name;
      _carbs.text = _quantity(food.carbsPer100g);
      if (_portionUnit == 'ml') _grams.clear();
      _portionUnit = 'g';
      _source = food.source;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      widget.item == null ? 'Aggiungi alimento' : 'Correggi alimento',
    ),
    content: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Alimento'),
            validator: (text) =>
                text?.trim().isNotEmpty == true ? null : 'Indica l’alimento.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _chooseFood,
              icon: const Icon(Icons.search),
              label: const Text('Cerca in tabella'),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _grams,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Porzione consumata ($_portionUnit)',
            ),
            validator: (value) => _validateAmount(value, 3000),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _carbs,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Carboidrati per 100 $_portionUnit',
            ),
            onChanged: (value) => setState(
              () => _source = value.trim().isEmpty
                  ? ''
                  : 'Valore inserito a mano',
            ),
            validator: (value) => _validateAmount(
              value,
              _portionUnit == 'ml' ? 200 : 100,
              allowZero: true,
            ),
          ),
          if (_source.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Fonte · $_source'),
            ),
          if (_isEstimate || widget.item?.estimated == true)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Porzione ancora stimata'),
              value: _isEstimate,
              onChanged: (value) =>
                  setState(() => _isEstimate = value ?? false),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          final carbs = _parseQuantity(_carbs.text);
          Navigator.pop(
            context,
            CareMealItem(
              name: _name.text.trim(),
              grams: _parseQuantity(_grams.text),
              carbsPer100g: carbs,
              source: carbs == null ? '' : _source,
              estimated: _isEstimate,
              portionUnit: _portionUnit,
            ),
          );
        },
        child: const Text('Conferma'),
      ),
    ],
  );
}

class _FoodSearch extends SearchDelegate<MealFood?> {
  _FoodSearch(String initial) : super(searchFieldLabel: 'Cerca un alimento') {
    query = initial.trim();
  }

  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(
      onPressed: () => query = '',
      tooltip: 'Cancella ricerca',
      icon: const Icon(Icons.close),
    ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    tooltip: 'Indietro',
    icon: const BackButtonIcon(),
  );

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final results = mealFoods.where((food) {
      final name = food.name.toLowerCase();
      return words.every(name.contains);
    }).toList();
    if (results.isEmpty) {
      return const Center(child: Text('Nessuna corrispondenza in tabella.'));
    }
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final food = results[index];
        return ListTile(
          title: Text(food.name),
          subtitle: Text(
            '${_quantity(food.carbsPer100g)} g carboidrati / 100 g · ${food.source}',
          ),
          onTap: () => close(context, food),
        );
      },
    );
  }
}

class _RecipeDialog extends StatefulWidget {
  const _RecipeDialog({this.recipe});
  final CareRecipe? recipe;

  @override
  State<_RecipeDialog> createState() => _RecipeDialogState();
}

class _RecipeDialogState extends State<_RecipeDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.recipe?.name);
  late final _weight = TextEditingController(
    text: widget.recipe == null ? null : _quantity(widget.recipe!.totalWeight),
  );
  late final _carbs = TextEditingController(
    text: widget.recipe == null ? null : _quantity(widget.recipe!.totalCarbs),
  );

  late final _portions = TextEditingController(
    text: widget.recipe?.portions?.toString(),
  );

  @override
  void dispose() {
    _name.dispose();
    _weight.dispose();
    _carbs.dispose();
    _portions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.recipe == null ? 'Nuova ricetta' : 'Modifica ricetta'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Nome'),
            validator: (text) =>
                text?.trim().isNotEmpty == true ? null : 'Indica un nome.',
          ),
          TextFormField(
            controller: _weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Peso finale della ricetta (g)',
            ),
            validator: (value) {
              final weight = _parseQuantity(value ?? '');
              return weight != null && weight > 0
                  ? null
                  : 'Indica il peso finale.';
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _carbs,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Carboidrati totali (g)',
            ),
            validator: (value) {
              final total = _parseQuantity(value ?? '');
              final weight = _parseQuantity(_weight.text);
              return total != null &&
                      total >= 0 &&
                      weight != null &&
                      total <= weight
                  ? null
                  : 'Indica un totale tra zero e il peso della ricetta.';
            },
          ),
          const SizedBox(height: 12),
          _RecipePortionsField(controller: _portions),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            CareRecipe(
              id: widget.recipe?.id ?? newCareId(),
              name: _name.text.trim(),
              totalWeight: _parseQuantity(_weight.text)!,
              totalCarbs: _parseQuantity(_carbs.text)!,
              portions: int.tryParse(_portions.text.trim()),
            ),
          );
        },
        child: const Text('Salva ricetta'),
      ),
    ],
  );
}

class _RecipePortionsField extends StatelessWidget {
  const _RecipePortionsField({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: const InputDecoration(
      labelText: 'Numero di porzioni (facoltativo)',
    ),
    validator: (value) {
      if (value?.trim().isEmpty ?? true) return null;
      final count = int.tryParse(value!.trim());
      return count != null && count > 0 && count <= 1000
          ? null
          : 'Indica un numero intero positivo.';
    },
  );
}
