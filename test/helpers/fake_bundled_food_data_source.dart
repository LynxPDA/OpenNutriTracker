import 'package:flutter/services.dart';
import 'package:opennutritracker/core/data/dbo/bundled_food_override_dbo.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

/// A [BundledFoodDataSource] over a table the test decides.
///
/// The real one reads `assets/data/bundled_foods.json` through `rootBundle`,
/// which needs a widget binding and parses 2 MB — neither belongs in a unit
/// test that is about the user's own tiers. This stands in, and answers only
/// what the test put in it.
class FakeBundledFoodDataSource extends BundledFoodDataSource {
  final List<MealEntity> rows;

  /// Corrections laid over [rows], keyed by `builtin:<slug>` exactly as the
  /// real store keys them, so the fake answers through the same join point.
  Map<String, BundledFoodOverrideDBO> overrides = {};

  FakeBundledFoodDataSource([this.rows = const []]) : super(rootBundle);

  @override
  bool get isLoaded => true;

  @override
  int get correctedCount => overrides.length;

  @override
  Future<void> load() async {}

  @override
  List<MealEntity> search(String query, {int limit = 40}) => rows
      .where((r) => (r.name ?? '').toLowerCase().contains(query.toLowerCase()))
      .map(_withOverride)
      .take(limit)
      .toList();

  @override
  MealEntity? byCode(String code) =>
      rows.where((r) => r.code == code).map(_withOverride).firstOrNull;

  /// The row as the app sees it: the asset's values, with the user's own
  /// laid over the fields they changed. Mirrors what the real source does, so
  /// a test over the fake proves the same rule the shipped path follows.
  MealEntity _withOverride(MealEntity base) {
    final override = overrides[base.code];
    if (override == null) return base;

    final n = base.nutriments;
    return MealEntity(
      code: base.code,
      name: override.nameFor('ru', base.name ?? ''),
      brands: base.brands,
      thumbnailImageUrl: base.thumbnailImageUrl,
      mainImageUrl: base.mainImageUrl,
      url: base.url,
      mealQuantity: base.mealQuantity,
      mealUnit: base.mealUnit,
      servingQuantity: base.servingQuantity,
      servingUnit: base.servingUnit,
      servingSize: base.servingSize,
      source: base.source,
      backendSource: base.backendSource,
      machineTranslatedName: base.machineTranslatedName,
      servingSizeIsLocalized: base.servingSizeIsLocalized,
      portions: base.portions,
      portionsUnavailable: base.portionsUnavailable,
      detailed: base.detailed,
      namesInOtherLanguages: base.namesInOtherLanguages,
      nutriments: MealNutrimentsEntity(
        energyKcal100: override.kcal ?? n.energyKcal100,
        carbohydrates100: override.carbs ?? n.carbohydrates100,
        fat100: override.fat ?? n.fat100,
        // A zero is a correction, not a missing value: only null means
        // "keep the asset's number".
        proteins100: override.protein ?? n.proteins100,
        sugars100: n.sugars100,
        saturatedFat100: n.saturatedFat100,
        fiber100: n.fiber100,
        monounsaturatedFat100: n.monounsaturatedFat100,
        polyunsaturatedFat100: n.polyunsaturatedFat100,
        transFat100: n.transFat100,
        cholesterol100: n.cholesterol100,
        sodium100: n.sodium100,
        potassium100: n.potassium100,
        magnesium100: n.magnesium100,
        calcium100: n.calcium100,
        iron100: n.iron100,
        zinc100: n.zinc100,
        phosphorus100: n.phosphorus100,
        vitaminA100: n.vitaminA100,
        vitaminC100: n.vitaminC100,
        vitaminD100: n.vitaminD100,
        vitaminB6100: n.vitaminB6100,
        vitaminB12100: n.vitaminB12100,
        niacin100: n.niacin100,
      ),
      localImagePath: override.localImagePath ?? base.localImagePath,
    );
  }
}
