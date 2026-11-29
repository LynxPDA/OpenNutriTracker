import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:opennutritracker/core/data/data_source/bundled_food_override_data_source.dart';
import 'package:opennutritracker/core/data/dbo/bundled_food_override_dbo.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

/// The food table that ships inside the APK.
///
/// Loaded once and held in memory: 6169 rows is a few megabytes of Dart
/// objects, which is less than a single product photo the OFF cache keeps
/// around, and it buys a search that answers before the network is asked —
/// including with no network at all.
///
/// The table is generated (see `docs/bundled-foods.md`) and read-only. It is
/// committed as `assets/data/bundled_foods.json`, so a rebuild of the app does
/// not change what a search returns.
class BundledFoodDataSource {
  static const assetPath = 'assets/data/bundled_foods.json';

  /// Token splitter shared by indexing and querying, so a name is broken into
  /// the same pieces it is looked up by.
  ///
  /// `ё` folds to `е` because the two spellings of one word ("копчёная",
  /// "копченая") must find each other, and no other Cyrillic letter is written
  /// both ways. Digits stay: "3.2%" and "витамин B12" are searchable parts.
  static final _tokenPattern = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  final AssetBundle _bundle;

  /// The user's corrections, or null when this instance is read-only.
  ///
  /// Optional so the asset can still answer when the box is not open yet —
  /// a search during the first frame gets the shipped numbers rather than
  /// throwing, and the next keystroke picks the corrections up.
  final BundledFoodOverrideDataSource? _overrides;

  BundledFoodDataSource(
    this._bundle, {
    BundledFoodOverrideDataSource? overrides,
  }) : _overrides = overrides;

  /// Null until [load] finishes. A search before that returns no rows rather
  /// than blocking the first frame; the caller retries on the next keystroke.
  List<_BundledFood>? _foods;

  /// Token → the rows that carry it, built once per locale at load time.
  ///
  /// One map for all locales rather than one per language: a Russian UI
  /// searching "oatmeal" should find "Овсянка", and a user may type in any of
  /// the five. The token already carries which language it came from, so the
  /// maps stay correct without a per-locale split.
  Map<String, List<_BundledFood>>? _index;

  bool get isLoaded => _foods != null;

  int get rowCount => _foods?.length ?? 0;

  /// Reads and indexes the asset. Idempotent, so a second call is a no-op —
  /// several blocs call it as they come alive.
  Future<void> load() async {
    if (_foods != null) return;

    final raw = await _bundle.loadString(assetPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final rows = (decoded['foods'] as List).cast<Map<String, dynamic>>();

    final foods = <_BundledFood>[];
    final index = <String, List<_BundledFood>>{};

    for (final row in rows) {
      final food = _BundledFood.fromJson(row);
      // A row with no name in any language cannot be found and cannot be
      // shown; `validate.dart` rejects one, so this only guards a bad asset.
      if (food.names.isEmpty) continue;
      foods.add(food);
      for (final token in food.tokens) {
        (index[token] ??= <_BundledFood>[]).add(food);
      }
    }

    _foods = foods;
    _index = index;
  }

  /// Rows whose name contains every token of [query], best match first.
  ///
  /// Every token must match (AND), so "курица варёная" does not return every
  /// chicken in the table. Within that set, a row whose name *starts* with the
  /// query sorts first: typing "греч" should put "Гречка варёная" above
  /// "Каша гречневая с молоком".
  List<MealEntity> search(String query, {int limit = 40}) {
    final foods = _foods;
    final index = _index;
    if (foods == null || index == null) return const [];

    final tokens = _tokenize(query);
    if (tokens.isEmpty) return const [];

    // Intersect the posting lists, smallest first: the rarest token is the
    // cheapest way to shrink the candidate set.
    //
    // A token matches every word it is a *prefix* of, not only a whole one.
    // The index is keyed by whole words, so a plain lookup made "греч" miss
    // "гречка", "курин" miss "курица" and "buckwheat" miss nothing only
    // because that word happens to be complete — a typed search stopped
    // working after three letters.
    final postings = <List<_BundledFood>>[];
    for (final token in tokens) {
      final hits = <_BundledFood>[];
      final seen = <_BundledFood>{};
      for (final entry in index.entries) {
        if (!entry.key.startsWith(token)) continue;
        for (final food in entry.value) {
          if (seen.add(food)) hits.add(food);
        }
      }
      if (hits.isEmpty) return const [];
      postings.add(hits);
    }
    postings.sort((a, b) => a.length.compareTo(b.length));

    var candidates = postings.first;
    for (final other in postings.skip(1)) {
      final keep = other.toSet();
      candidates = candidates.where(keep.contains).toList();
      if (candidates.isEmpty) return const [];
    }

    final prefix = _fold(query);
    final ranked = [...candidates];
    ranked.sort((a, b) {
      final aExact = a.matchesPrefix(prefix) ? 0 : 1;
      final bExact = b.matchesPrefix(prefix) ? 0 : 1;
      if (aExact != bExact) return aExact.compareTo(bExact);
      // Shorter name first within a tier: "Гречка" beats "Гречка зелёная
      // варёная" when both match, which is also the order a dictionary uses.
      final byLength = a.sortKey.length.compareTo(b.sortKey.length);
      if (byLength != 0) return byLength;
      return a.sortKey.compareTo(b.sortKey);
    });

    return ranked.take(limit).map(_toMealEntity).toList();
  }

  /// The rows in the table, for a caller that wants everything (the "Base
  /// foods" chip with an empty query). Capped because a list of 6169 cards is
  /// not a screen anyone scrolls.
  List<MealEntity> all({int limit = 100}) {
    final foods = _foods;
    if (foods == null) return const [];
    return foods.take(limit).map(_toMealEntity).toList();
  }

  /// The row a `builtin:` code names, or null when it is not in this build.
  ///
  /// A code can outlive its row: a table rebuild may drop a food someone
  /// logged months ago. The diary keeps its snapshot (so the entry still
  /// renders), and this returns null rather than a wrong food.
  MealEntity? byCode(String code) {
    final foods = _foods;
    if (foods == null) return null;
    for (final food in foods) {
      if (food.id == code) return _toMealEntity(food);
    }
    return null;
  }

  /// A shipped row with the user's correction laid over it, or the row itself.
  ///
  /// The single join point: [search], [all] and [byCode] all go through here,
  /// so a corrected row cannot look one way in the list and another when it is
  /// opened.
  MealEntity _toMealEntity(_BundledFood food) =>
      food.toMealEntity(_overrides?.overrideFor(food.id));

  /// Rows the user has corrected, for Settings to count. A row whose slug is
  /// not in this build is still counted: it is still the user's correction,
  /// even though nothing shows it until the row comes back.
  int get correctedCount => _overrides?.count ?? 0;

  static List<String> _tokenize(String text) =>
      _tokenPattern.allMatches(_fold(text)).map((m) => m.group(0)!).toList();

  static String _fold(String text) =>
      text.toLowerCase().replaceAll('ё', 'е').trim();
}

/// One row of the shipped table, kept close to its JSON shape: the asset is the
/// only source, and a second model would have to be kept in step with it.
class _BundledFood {
  final String id;
  final Map<String, String> names;
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;

  /// Nutrients the table carries, already keyed by the app's own field names.
  /// Most rows have none, which is why they are a map and not columns.
  final Map<String, double> micros;

  /// Every token of every name, folded — the keys this row is filed under.
  final List<String> tokens;

  /// The name to show and to sort by: the Russian one, because the table is a
  /// Russian catalogue and a brand has no other.
  final String sortKey;

  const _BundledFood({
    required this.id,
    required this.names,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.micros,
    required this.tokens,
    required this.sortKey,
  });

  factory _BundledFood.fromJson(Map<String, dynamic> json) {
    final names = (json['names'] as Map?)?.cast<String, String>() ?? const {};
    final micros = <String, double>{};
    for (final entry in json.entries) {
      if (_reservedKeys.contains(entry.key)) continue;
      final value = entry.value;
      if (value is num && value > 0) micros[entry.key] = value.toDouble();
    }
    final tokens = <String>{
      for (final name in names.values) ...BundledFoodDataSource._tokenize(name),
    }.toList();

    return _BundledFood(
      id: json['id'] as String,
      names: names,
      kcal: (json['kcal'] as num).toDouble(),
      protein: (json['protein'] as num).toDouble(),
      fat: (json['fat'] as num).toDouble(),
      carbs: (json['carbs'] as num).toDouble(),
      micros: micros,
      tokens: tokens,
      sortKey: names['ru'] ?? names.values.first,
    );
  }

  /// The keys the table uses for something other than a nutrient. Anything not
  /// listed here is read as a micronutrient, so a new one in the asset needs no
  /// change on this side.
  static const _reservedKeys = {
    'id',
    'unit',
    'names',
    'translated',
    'kcal',
    'protein',
    'fat',
    'carbs',
  };

  bool matchesPrefix(String foldedQuery) =>
      _fold(sortKey).startsWith(foldedQuery) ||
      // A Latin UI searching "buckwheat" should rank "Grechka" by prefix the
      // same way a Russian one does.
      names.values.any((n) => _fold(n).startsWith(foldedQuery));

  static String _fold(String text) =>
      text.toLowerCase().replaceAll('ё', 'е').trim();

  /// The row as the rest of the app sees a food.
  ///
  /// Values are per 100 g, which is what `mealUnit` says, so a portion picker
  /// offers grams rather than a guess at a serving this table does not have.
  MealEntity toMealEntity(BundledFoodOverrideDBO? override) {
    final names = override == null
        ? this.names
        : {...this.names, ...override.names};
    return MealEntity(
      code: id,
      name: names[AppLocale.localeName] ?? names['ru'] ?? sortKey,
      url: null,
      mealQuantity: '100',
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: null,
      servingSize: null,
      localImagePath: override?.localImagePath,
      namesInOtherLanguages: names,
      nutriments: MealNutrimentsEntity(
        energyKcal100: override?.kcal ?? kcal,
        proteins100: override?.protein ?? protein,
        fat100: override?.fat ?? fat,
        carbohydrates100: override?.carbs ?? carbs,
        fiber100: micros['fiber'],
        sugars100: micros['sugars'],
        saturatedFat100: micros['saturatedFat'],
        monounsaturatedFat100: micros['monounsaturatedFat'],
        polyunsaturatedFat100: micros['polyunsaturatedFat'],
        cholesterol100: micros['cholesterol'],
        sodium100: micros['sodium'],
        potassium100: micros['potassium'],
        magnesium100: micros['magnesium'],
        calcium100: micros['calcium'],
        iron100: micros['iron'],
        zinc100: micros['zinc'],
        phosphorus100: micros['phosphorus'],
        vitaminA100: micros['vitaminA'],
        vitaminC100: micros['vitaminC'],
        vitaminD100: micros['vitaminD'],
        vitaminB6100: micros['vitaminB6'],
        vitaminB12100: micros['vitaminB12'],
        niacin100: micros['vitaminB3'],
        vitaminB1100: micros['vitaminB1'],
        vitaminB2100: micros['vitaminB2'],
        vitaminB5100: micros['vitaminB5'],
        vitaminE100: micros['vitaminE'],
        vitaminK100: micros['vitaminK'],
        folate100: micros['folate'],
        biotin100: micros['biotin'],
        choline100: micros['choline'],
        copper100: micros['copper'],
        manganese100: micros['manganese'],
        selenium100: micros['selenium'],
        iodine100: micros['iodine'],
        chromium100: micros['chromium'],
        molybdenum100: micros['molybdenum'],
        fluoride100: micros['fluoride'],
        omega3100: micros['omega3'],
        omega6100: micros['omega6'],
        alcohol100: micros['alcohol'],
      ),
      source: MealSourceEntity.builtin,
    );
  }
}
