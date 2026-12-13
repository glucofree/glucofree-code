// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'glucose.dart';

String newCareId() {
  final random = Random.secure();
  return base64UrlEncode(List.generate(18, (_) => random.nextInt(256)));
}

class CareMealItem {
  const CareMealItem({
    required this.name,
    this.grams,
    this.carbsPer100g,
    this.source = '',
    this.sources = const [],
    this.nutritionVerification = '',
    this.estimated = false,
    this.portionUnit = 'g',
  });

  factory CareMealItem.fromJson(Map<String, dynamic> json) => CareMealItem(
    name: json['name'] as String,
    grams: (json['grams'] as num?)?.toDouble(),
    carbsPer100g: (json['carbsPer100g'] as num?)?.toDouble(),
    source: json['source'] as String? ?? '',
    sources: (json['sources'] as List? ?? const [])
        .whereType<Map>()
        .map((source) => Map<String, Object?>.from(source))
        .toList(growable: false),
    nutritionVerification: json['nutritionVerification'] as String? ?? '',
    estimated: json['estimated'] == true,
    portionUnit: json['portionUnit'] == 'ml' ? 'ml' : 'g',
  );

  final String name;
  final double? grams;
  final double? carbsPer100g;
  final String source;
  final List<Map<String, Object?>> sources;
  final String nutritionVerification;
  final bool estimated;
  final String portionUnit;

  Map<String, Object?> toJson() => {
    'name': name,
    'grams': grams,
    'carbsPer100g': carbsPer100g,
    'source': source,
    'sources': sources,
    'nutritionVerification': nutritionVerification,
    'estimated': estimated,
    if (portionUnit != 'g') 'portionUnit': portionUnit,
  };
}

class CareEvent {
  const CareEvent({
    required this.id,
    required this.at,
    required this.kind,
    required this.label,
    this.note = '',
    this.carbs,
    this.manualCarbs = false,
    this.mealItems = const [],
    this.manualMgDl,
    this.insulinUnits,
    this.estimated = false,
  });

  factory CareEvent.fromJson(Map<String, dynamic> json) => CareEvent(
    id: json['id'] as String,
    at: DateTime.parse(json['at'] as String).toLocal(),
    kind: json['kind'] as String,
    label: json['label'] as String,
    note: json['note'] as String? ?? '',
    carbs: (json['carbs'] as num?)?.toDouble(),
    manualCarbs: json['manualCarbs'] == true,
    mealItems: List.unmodifiable(
      (json['mealItems'] as List? ?? const []).map(
        (item) => CareMealItem.fromJson(item as Map<String, dynamic>),
      ),
    ),
    manualMgDl: json['manualMgDl'] as int?,
    insulinUnits: (json['insulinUnits'] as num?)?.toDouble(),
    estimated: json['estimated'] == true,
  );

  final String id;
  final DateTime at;
  final String kind;
  final String label;
  final String note;
  final double? carbs;
  final bool manualCarbs;
  final List<CareMealItem> mealItems;
  final int? manualMgDl;
  final double? insulinUnits;
  final bool estimated;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'kind': kind,
    'label': label,
    'note': note,
    'carbs': carbs,
    'manualCarbs': manualCarbs,
    'mealItems': mealItems,
    'manualMgDl': manualMgDl,
    'insulinUnits': insulinUnits,
    'estimated': estimated,
  };
}

class CareRecipe {
  const CareRecipe({
    required this.id,
    required this.name,
    required this.totalWeight,
    required this.totalCarbs,
    this.portions,
  });

  factory CareRecipe.fromJson(Map<String, dynamic> json) => CareRecipe(
    id: json['id'] as String,
    name: json['name'] as String,
    totalWeight: (json['totalWeight'] as num).toDouble(),
    totalCarbs: (json['totalCarbs'] as num).toDouble(),
    portions: json['portions'] as int?,
  );

  final String id;
  final String name;
  final double totalWeight;
  final double totalCarbs;
  final int? portions;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'totalWeight': totalWeight,
    'totalCarbs': totalCarbs,
    'portions': portions,
  };
}

class TherapyProfile {
  const TherapyProfile({
    required this.id,
    required this.effectiveAt,
    required this.method,
    required this.insulin,
    this.basal = '',
    this.details = '',
  });

  factory TherapyProfile.fromJson(Map<String, dynamic> json) => TherapyProfile(
    id: json['id'] as String,
    effectiveAt: DateTime.parse(json['effectiveAt'] as String).toLocal(),
    method: json['method'] as String,
    insulin: json['insulin'] as String,
    basal: json['basal'] as String? ?? '',
    details: json['details'] as String? ?? '',
  );

  final String id;
  final DateTime effectiveAt;
  final String method;
  final String insulin;
  final String basal;
  final String details;

  Map<String, Object?> toJson() => {
    'id': id,
    'effectiveAt': effectiveAt.toUtc().toIso8601String(),
    'method': method,
    'insulin': insulin,
    'basal': basal,
    'details': details,
  };
}

class CareFavorite {
  const CareFavorite({
    required this.id,
    required this.name,
    required this.items,
  });
  factory CareFavorite.fromJson(Map<String, dynamic> json) => CareFavorite(
    id: json['id'] as String,
    name: json['name'] as String,
    items: List.unmodifiable(
      (json['items'] as List).map(
        (item) => CareMealItem.fromJson(item as Map<String, dynamic>),
      ),
    ),
  );

  final String id;
  final String name;
  final List<CareMealItem> items;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'items': items};
}

class CareVisitEpisode {
  const CareVisitEpisode({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.source,
    this.note = '',
    this.readings = const [],
  });

  factory CareVisitEpisode.fromJson(Map<String, dynamic> json) =>
      CareVisitEpisode(
        id: json['id'] as String,
        title: json['title'] as String,
        start: DateTime.parse(json['start'] as String).toLocal(),
        end: DateTime.parse(json['end'] as String).toLocal(),
        source: json['source'] as String,
        note: json['note'] as String? ?? '',
        readings: List.unmodifiable(
          (json['readings'] as List? ?? const []).map((row) {
            final values = row as List;
            return GlucoseReading(
              DateTime.fromMillisecondsSinceEpoch(values[0] as int),
              values[1] as int,
            );
          }),
        ),
      );

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String source;
  final String note;
  final List<GlucoseReading> readings;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'start': start.toUtc().toIso8601String(),
    'end': end.toUtc().toIso8601String(),
    'source': source,
    'note': note,
    'readings': [
      for (final row in readings)
        [row.timestamp.millisecondsSinceEpoch, row.mgDl],
    ],
  };
}

const careVisitLimit = 3;

class CareStore extends ChangeNotifier {
  CareStore([this.storage = const FlutterSecureStorage()]);
  static const _key = 'care.data.v1';

  final FlutterSecureStorage storage;
  List<CareEvent> events = const [];
  List<CareRecipe> recipes = const [];
  List<TherapyProfile> profiles = const [];
  List<CareFavorite> favorites = const [];
  List<CareVisitEpisode> visitEpisodes = const [];
  String visitQuestions = '';
  bool ready = false;
  String? error;
  bool _disposed = false;
  Future<void> _pending = Future.value();

  Future<void> load() async {
    ready = false;
    error = null;
    try {
      final stored = await storage.read(key: _key);
      if (stored != null) {
        final data = jsonDecode(stored) as Map<String, dynamic>;
        events = _decode(data, 'events', CareEvent.fromJson);
        recipes = _decode(data, 'recipes', CareRecipe.fromJson);
        profiles = _decode(data, 'profiles', TherapyProfile.fromJson);
        favorites = _decode(data, 'favorites', CareFavorite.fromJson);
        visitEpisodes = _decode(
          data,
          'visitEpisodes',
          CareVisitEpisode.fromJson,
        );
        visitQuestions = data['visitQuestions'] as String? ?? '';
      }
      ready = true;
    } catch (_) {
      error = 'Impossibile aprire i dati locali. Riapri GlucoFree e riprova.';
    }
    if (!_disposed) notifyListeners();
  }

  List<T> _decode<T>(
    Map<String, dynamic> data,
    String key,
    T Function(Map<String, dynamic>) read,
  ) => List.unmodifiable(
    (data[key] as List? ?? const []).map(
      (item) => read(item as Map<String, dynamic>),
    ),
  );

  Future<void> _save(
    String id, {
    CareEvent? event,
    CareRecipe? recipe,
    TherapyProfile? profile,
    CareFavorite? favorite,
    CareVisitEpisode? episode,
    String? questions,
    required String collection,
  }) {
    final task = _pending.then((_) async {
      if (!ready || _disposed) throw StateError('Diario non disponibile');
      final nextEvents = (collection == 'events' || event != null)
          ? ([...events.where((item) => item.id != (event?.id ?? id)), ?event]
              ..sort((a, b) => b.at.compareTo(a.at)))
          : events;
      final nextRecipes = (collection == 'recipes' || recipe != null)
          ? ([
              ...recipes.where((item) => item.id != (recipe?.id ?? id)),
              ?recipe,
            ]..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            ))
          : recipes;
      final nextProfiles = collection == 'profiles'
          ? ([...profiles.where((item) => item.id != id), ?profile]
              ..sort((a, b) => b.effectiveAt.compareTo(a.effectiveAt)))
          : profiles;
      final nextFavorites = collection == 'favorites'
          ? [?favorite, ...favorites.where((item) => item.id != id)]
          : favorites;
      final nextEpisodes = collection == 'visit'
          ? [...visitEpisodes.where((item) => item.id != id), ?episode]
          : visitEpisodes;
      if (nextEpisodes.length > careVisitLimit) {
        throw StateError('Limite episodi raggiunto');
      }
      final nextQuestions = questions ?? visitQuestions;
      await storage.write(
        key: _key,
        value: jsonEncode({
          'events': nextEvents,
          'recipes': nextRecipes,
          'profiles': nextProfiles,
          'favorites': nextFavorites,
          'visitEpisodes': nextEpisodes,
          'visitQuestions': nextQuestions,
        }),
      );
      events = List.unmodifiable(nextEvents);
      recipes = List.unmodifiable(nextRecipes);
      profiles = List.unmodifiable(nextProfiles);
      favorites = List.unmodifiable(nextFavorites);
      visitEpisodes = List.unmodifiable(nextEpisodes);
      visitQuestions = nextQuestions;
      if (!_disposed) notifyListeners();
    });
    _pending = task.catchError((Object _) {});
    return task;
  }

  Future<void> putMealWithRecipe(CareEvent event, CareRecipe recipe) =>
      _save(event.id, event: event, recipe: recipe, collection: 'events');
  Future<void> putEvent(CareEvent event) =>
      _save(event.id, event: event, collection: 'events');
  Future<void> removeEvent(String id) => _save(id, collection: 'events');
  Future<void> putRecipe(CareRecipe recipe) =>
      _save(recipe.id, recipe: recipe, collection: 'recipes');
  Future<void> removeRecipe(String id) => _save(id, collection: 'recipes');
  Future<void> putProfile(TherapyProfile profile) =>
      _save(profile.id, profile: profile, collection: 'profiles');
  Future<void> removeProfile(String id) => _save(id, collection: 'profiles');

  Future<void> putFavorite(CareFavorite value) =>
      _save(value.id, favorite: value, collection: 'favorites');
  Future<void> removeFavorite(String id) => _save(id, collection: 'favorites');
  Future<void> putVisitEpisode(CareVisitEpisode value) =>
      _save(value.id, episode: value, collection: 'visit');
  Future<void> removeVisitEpisode(String id) => _save(id, collection: 'visit');
  Future<void> putVisitQuestions(String value) =>
      _save('', questions: value, collection: 'visitQuestions');

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
