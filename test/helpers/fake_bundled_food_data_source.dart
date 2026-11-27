import 'package:flutter/services.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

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
  Map<String, Object> overrides = {};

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
      .take(limit)
      .toList();

  @override
  MealEntity? byCode(String code) =>
      rows.where((r) => r.code == code).firstOrNull;
}
