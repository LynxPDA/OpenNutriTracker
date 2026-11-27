import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';

/// The local tiers of the food search find a food by a phrase that names it.
///
/// This is the half of the search the app fully controls: custom meals,
/// recipes and recent intake are on the device, so a miss here is the app's
/// own bug rather than a database's gap. It was a `String.contains`, which
/// made the user's own tier the *weakest* match in the stack — someone who
/// had added "Колбаса копчёная" could not find it by typing "Колбаса
/// копченая", let alone by the phrase a meal line produces.
///
/// The last test is the one that matters: it asks what the reported meal
/// line resolves to, end to end through the parser, so a parser change and a
/// search change that each look right in isolation cannot both be wrong
/// quietly.
void main() {
  late SearchProductsUseCase useCase;
  late _FakeCustomMealDataSource customMeals;
  late _FakeRecipeDataSource recipes;
  late _FakeGetIntakeUsecase intakes;

  setUp(() {
    customMeals = _FakeCustomMealDataSource();
    recipes = _FakeRecipeDataSource();
    intakes = _FakeGetIntakeUsecase();
    useCase = SearchProductsUseCase(
      _FakeProductsRepository(),
      intakes,
      customMeals,
      _FakeRemoteSearchCacheDataSource(),
      recipes,
      _FakeGetConfigUsecase(),
    );

    customMeals.meals.addAll([
      _meal('Колбаса копчёная'),
      _meal('Греческий йогурт 2%'),
      _meal('Фокачча'),
      _meal('Сахар'),
      _meal('Кофе эспрессо'),
      _meal('Greek Yoghurt 2%'),
      _meal('Dark Chocolate', brands: 'Lindt'),
    ]);
  });

  Future<List<String>> found(String query) async {
    final result = await useCase.searchOFFProductsByString(query);
    return [for (final meal in result.meals) meal.name ?? ''];
  }

  test('a declension of the name finds it', () async {
    for (final query in ['колбаса', 'колбасу', 'колбасой', 'колбасы']) {
      expect(await found(query), contains('Колбаса копчёная'), reason: query);
    }
  });

  test('an adjective with a different ending still answers', () async {
    // "копченая" and "копчёная" differ in one letter in the middle as well
    // as at the end; only the ending is folded, so this passes on the stem
    // of the noun and the shared start of the adjective.
    expect(await found('колбаса копченая'), contains('Колбаса копчёная'));
  });

  test('a longer phrase still finds the shorter name', () async {
    expect(
      await found('нарезка копченой колбасы с фокаччей'),
      contains('Колбаса копчёная'),
    );
  });

  test('adding a word narrows rather than widens', () async {
    expect(await found('колбаса'), contains('Колбаса копчёная'));
    expect(await found('колбаса сыр'), isEmpty);
  });

  test('a two-letter query does not match half the box', () async {
    // Stemming "сы" to "с" would. Nothing at that length has an ending to
    // fold, so the query has to answer in full.
    expect(await found('сы'), isEmpty);
  });

  test('English still matches', () async {
    expect(await found('yoghurt'), contains('Greek Yoghurt 2%'));
    expect(await found('greek yoghurt'), contains('Greek Yoghurt 2%'));
  });

  test('a brand is searchable, and inflected too', () async {
    expect(await found('Lindt'), contains('Dark Chocolate'));
    expect(await found('lindta'), contains('Dark Chocolate'));
  });

  test('a blank query returns no local rows', () async {
    // Not "everything": the local tiers are filters, and an empty filter
    // would put the whole custom box, every recipe and the recent-intake
    // history on screen the moment the field is cleared. A blank query
    // returns the remote page alone, which here is empty.
    final result = await useCase.searchOFFProductsByString('   ');
    expect(result.meals, isEmpty);
  });

  test('the reported meal line resolves to the user\'s own foods', () async {
    // The whole point, end to end: each segment of the line, searched as the
    // parser now emits it, finds the food that was added by hand.
    for (final (query, expected) in [
      ('Бутерброд нарезка копченой колбасы с фокаччей', 'Колбаса копчёная'),
      ('кофе эспрессо с 2 ложками сахара', 'Кофе эспрессо'),
      ('Греческий йогурт с гранолой 2%', 'Греческий йогурт 2%'),
    ]) {
      expect(await found(query), contains(expected), reason: query);
    }
  });
}

MealDBO _meal(String name, {String? brands}) => MealDBO(
  code: null,
  name: name,
  brands: brands,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  source: MealSourceDBO.custom,
  nutriments: MealNutrimentsDBO(
    energyKcal100: 100,
    carbohydrates100: 0,
    fat100: 0,
    proteins100: 0,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
    sodium100: null,
  ),
);

class _FakeProductsRepository implements ProductsRepository {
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
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeGetIntakeUsecase implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeGetConfigUsecase implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    foodSourceToggles: const <String, bool>{},
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeCustomMealDataSource implements CustomMealDataSource {
  final List<MealDBO> meals = [];

  @override
  List<MealDBO> getAllCustomMeals() => meals;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeRecipeDataSource implements RecipeDataSource {
  @override
  List<RecipeDBO> getAllRecipes() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeRemoteSearchCacheDataSource implements RemoteSearchCacheDataSource {
  @override
  List<MealDBO> getAll() => const [];

  @override
  List<MealDBO> getAllByMostRecentlyTouched() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}
