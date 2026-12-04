import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_ingredient_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/resolve_parsed_meals_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/util/meal_text_parser.dart';

/// What a described meal resolves to when the food is the user's own.
///
/// The resolver goes through `SearchProductsUseCase`, and that class searches
/// four local tiers before it ever needs the network: hand-added foods,
/// recipes, the recent-intake history and the remote-result cache. That is
/// load-bearing for the AI path specifically — a user who works offline, or
/// whose food simply is not in Open Food Facts, only ever gets an answer from
/// one of those four. Nothing asserted it. A refactor that reached the remote
/// sources directly would have looked correct in every existing test, because
/// the existing resolver tests stub the search rather than run it.
///
/// These tests run the real search over fake boxes, so the tier that answers
/// is the one the app would really use.
void main() {
  late _FakeCustomMealDataSource customMeals;
  late _FakeRecipeDataSource recipes;
  late _FakeGetIntakeUsecase intakes;
  late _FakeRemoteSearchCacheDataSource cache;
  late ResolveParsedMealsUseCase resolver;

  setUp(() {
    customMeals = _FakeCustomMealDataSource();
    recipes = _FakeRecipeDataSource();
    intakes = _FakeGetIntakeUsecase();
    cache = _FakeRemoteSearchCacheDataSource();
    resolver = ResolveParsedMealsUseCase(
      SearchProductsUseCase(
        _FakeProductsRepository(),
        intakes,
        customMeals,
        cache,
        recipes,
        _FakeGetConfigUsecase(),
      ),
    );
  });

  ParsedMealItem item(String query, {double? quantity = 100}) =>
      ParsedMealItem(query: query, quantity: quantity, unit: 'g');

  Future<List<String>> resolvedNames(String query) async {
    final resolved = await resolver.resolve([item(query)]);
    return [for (final c in resolved.single.candidates) c.name ?? ''];
  }

  /// Whether [query] resolves to something rather than to nothing. The
  /// distinction the screen draws: a row with no candidates says "не удалось
  /// сопоставить" and cannot be logged without quick-add.
  Future<bool> resolves(String query) async {
    final resolved = await resolver.resolve([item(query)]);
    return resolved.single.candidates.isNotEmpty;
  }

  test("a hand-added food answers the resolver", () async {
    customMeals.meals.add(_meal('Колбаса копчёная', MealSourceDBO.custom));

    expect(await resolves('Колбаса копчёная'), isTrue);
    expect(await resolvedNames('Колбаса копчёная'),
        contains('Колбаса копчёная'));
  });

  test('a hand-added food answers an inflected phrase', () async {
    // What a meal line actually produces: "нарезка копченой колбасы" is not
    // what the user typed into the custom-meal box.
    customMeals.meals.add(_meal('Колбаса копчёная', MealSourceDBO.custom));

    expect(await resolves('нарезка копченой колбасы с фокаччей'), isTrue);
  });

  test('a recipe answers the resolver', () async {
    recipes.recipes.add(
      _recipe('Овсянка с бананом', ingredients: const ['Овсянка', 'Банан']),
    );

    expect(await resolves('овсянка с бананом'), isTrue);
  });

  test('a recipe survives an inflected phrase', () async {
    recipes.recipes.add(_recipe('Овсянка с бананом'));

    expect(await resolves('овсянки с бананом'), isTrue);
  });

  test('a cached remote result answers the resolver', () async {
    // A product the user scanned or searched once, then went offline. The
    // cache is the only place this food exists on the device.
    cache.meals.add(_meal('Фокачча', MealSourceDBO.off));

    expect(await resolves('фокачча'), isTrue);
    expect(await resolvedNames('фокачча'), contains('Фокачча'));
  });

  test('a logged food whose template is gone does not answer the resolver',
      () async {
    // This used to resolve, and deliberately no longer does. The diary is not
    // a search source: a row that exists only because it was typed in once
    // would otherwise be offered back as a match for every later phrase, and
    // an inexact AI resolution writing into the same tier would fill search
    // with rows nobody chose. The resolver reads the same tiers search does,
    // so it follows the same rule.
    intakes.intake.add(_intake(_meal('Греческий йогурт 2%', MealSourceDBO.custom)));

    expect(await resolves('греческий йогурт'), isFalse);
  });

  test('a logged food kept in the library still answers the resolver',
      () async {
    // The other half: once the food is in the library it *is* one of the
    // user's own, and logging it must not hide it.
    final yogurt = _meal('Греческий йогурт 2%', MealSourceDBO.custom);
    customMeals.meals.add(yogurt);
    intakes.intake.add(_intake(yogurt));

    expect(await resolves('греческий йогурт'), isTrue);
  });

  test('a food in none of the four tiers does not resolve', () async {
    // The other half of the promise: these tests must be able to fail. If
    // everything resolved, the four above would prove nothing.
    expect(await resolves('сметана'), isFalse);
  });

  test("the user's own food outranks a remote hit", () async {
    // A hand-added "Рис" is what the user means by "рис", even though the
    // database has thousands of rices. The resolver auto-selects the first
    // candidate, so ordering here decides what gets logged.
    customMeals.meals.add(_meal('Рис', MealSourceDBO.custom));

    final names = await resolvedNames('рис');
    expect(names.first, 'Рис');
  });
}

MealDBO _meal(String name, MealSourceDBO source) => MealDBO(
  code: null,
  name: name,
  brands: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  source: source,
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

RecipeDBO _recipe(String name, {List<String> ingredients = const []}) =>
    RecipeDBO(
      id: name,
      name: name,
      description: null,
      ingredients: [
        for (final i in ingredients)
          RecipeIngredientDBO(
            snapshotMeal: _meal(i, MealSourceDBO.custom),
            amount: 100,
            unit: 'g',
            convertedAmountG: 100,
          ),
      ],
      totalWeightG: 100,
      aggregatedNutrimentsPer100: MealNutrimentsDBO(
        energyKcal100: 100,
        carbohydrates100: 0,
        fat100: 0,
        proteins100: 0,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
        sodium100: null,
      ),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      servingsCount: 1,
      tags: const [],
      imagePath: null,
    );

IntakeEntity _intake(MealDBO meal) => IntakeEntity(
  id: '1',
  meal: MealEntity.fromMealDBO(meal),
  amount: 100,
  unit: 'g',
  type: IntakeTypeEntity.breakfast,
  dateTime: DateTime(2026, 8, 10),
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
  final List<IntakeEntity> intake = [];

  @override
  Future<List<IntakeEntity>> getRecentIntake() async => intake;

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
  final List<RecipeDBO> recipes = [];

  @override
  List<RecipeDBO> getAllRecipes() => recipes;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeRemoteSearchCacheDataSource implements RemoteSearchCacheDataSource {
  final List<MealDBO> meals = [];

  @override
  List<MealDBO> getAll() => meals;

  @override
  List<MealDBO> getAllByMostRecentlyTouched() => meals;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}
