import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/food_source_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';

/// The shipped table was a source in Settings and never a source in search:
/// `BundledFoodDataSource.search()` existed and was tested, but nothing in
/// `lib/` called it. A food that lives only in the asset — most of its 7090
/// rows, and every generic word like "грибы" — could not be found at all.
void main() {
  late BundledFoodDataSource table;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AppLocale.select('ru');
    table = BundledFoodDataSource(rootBundle);
    await table.load();
  });

  tearDownAll(() => AppLocale.select(null));

  SearchProductsUseCase useCaseWith({bool bundledEnabled = true}) =>
      SearchProductsUseCase(
        _NoResultsRepository(),
        _NoIntakes(),
        _NoCustomMeals(),
        _NoCache(),
        _NoRecipes(),
        _Config(bundledEnabled),
        table,
      );

  test('a word from the shipped table is found', () async {
    final result = await useCaseWith().searchOFFProductsByString('грибы');

    expect(
      result.meals.map((m) => m.name),
      contains('Белые грибы Hortex'),
      reason: 'a row that exists only in the asset answers the query',
    );
  });

  test('a prefix finds the row, the way typing works', () async {
    final result = await useCaseWith().searchOFFProductsByString('шампиньон');

    expect(
      result.meals.map((m) => m.name),
      contains('Шампиньоны'),
      reason: 'a half-typed word must still find the food',
    );
  });

  test('the switch in Settings turns the table off', () async {
    final result = await useCaseWith(
      bundledEnabled: false,
    ).searchOFFProductsByString('грибы');

    expect(
      result.meals.where((m) => m.source == MealSourceEntity.builtin),
      isEmpty,
      reason: 'a source switched off contributes nothing',
    );
  });

  test('a bundled row says it is one, so the card can label it', () async {
    final result = await useCaseWith().searchOFFProductsByString('шампиньон');
    final bundled = result.meals.where(
      (m) => m.source == MealSourceEntity.builtin,
    );

    expect(bundled, isNotEmpty);
    expect(bundled.first.code, startsWith('builtin:'));
  });
}

class _NoResultsRepository implements ProductsRepository {
  @override
  Future<List<MealEntity>> getOFFProductsByString(String searchString) async =>
      const [];

  @override
  Future<List<MealEntity>> getSupabaseFoodsByString(
    String searchString, {
    bool forResolution = false,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}

class _NoIntakes implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}

class _NoCustomMeals implements CustomMealDataSource {
  @override
  List<MealDBO> getAllCustomMeals() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}

class _NoRecipes implements RecipeDataSource {
  @override
  List<RecipeDBO> getAllRecipes() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}

class _NoCache implements RemoteSearchCacheDataSource {
  @override
  List<MealDBO> getAll() => const [];

  @override
  List<MealDBO> getAllByMostRecentlyTouched() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}

class _Config implements GetConfigUsecase {
  final bool bundled;
  _Config(this.bundled);

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    foodSourceToggles: {FoodSourceEntity.bundled.code: bundled},
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}
