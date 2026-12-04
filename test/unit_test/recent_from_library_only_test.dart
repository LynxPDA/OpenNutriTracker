import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_temp_dir.dart';

/// Recent is a list of foods to log again, and it is built from the diary.
/// That is fine for a food the user keeps — but a Quick Add row typed once is
/// also a diary row, and it used to sit in Recent forever. The rule pinned
/// here: a `custom` row shows only when the same food is reachable from the
/// library or a recipe. Anything else stays in the diary, where it belongs,
/// and out of the list that searches the user's own food.
/// Every row is logged at a distinct minute so a resorted list would show up
/// as a wrong order rather than as a coin flip between equal timestamps.
final _loggedAt = DateTime(2026, 5, 1, 12);

void main() {
  setUp(() {
    setUpHiveTempDir();
  });

  MealDBO meal(String name, {String? code}) => MealDBO(
    code: code,
    name: name,
    brands: null,
    thumbnailImageUrl: null,
    mainImageUrl: null,
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: 'g',
    servingSize: null,
    nutriments: MealNutrimentsDBO(
      energyKcal100: 100,
      carbohydrates100: 10,
      fat100: 5,
      proteins100: 3,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    ),
    source: MealSourceDBO.custom,
  );

  IntakeEntity intake(MealDBO meal) => IntakeEntity(
    id: meal.name ?? '',
    unit: 'g',
    amount: 100,
    type: IntakeTypeEntity.lunch,
    meal: MealEntity.fromMealDBO(meal),
    dateTime: _loggedAt,
  );

  Future<RecentMealBloc> blocWith({
    required List<IntakeEntity> diary,
    required List<MealDBO> library,
    required List<RecipeDBO> recipes,
  }) async {
    final customMealBox = await Hive.openBox<MealDBO>('custom_meals');
    final recipeBox = await Hive.openBox<RecipeDBO>('recipes');
    final provider = FakeHiveDBProvider(
      customMealBox: customMealBox,
      recipeBox: recipeBox,
    );
    final customMealDataSource = CustomMealDataSource(provider);
    final recipeDataSource = RecipeDataSource(provider);
    for (final meal in library) {
      await customMealDataSource.saveCustomMeal(meal);
    }
    for (final recipe in recipes) {
      await recipeDataSource.saveRecipe(recipe);
    }
    return RecentMealBloc(
      _FakeIntakes(diary),
      _FakeConfig(),
      customMealDataSource,
      recipeDataSource,
    );
  }

  Future<List<String>> names(RecentMealBloc bloc) async {
    bloc.add(const LoadRecentMealEvent(searchString: ''));
    final state = await bloc.stream
        .firstWhere((s) => s is RecentMealLoadedState)
        .timeout(const Duration(seconds: 5));
    return (state as RecentMealLoadedState).recentMeals
        .map((m) => m.name ?? '')
        .toList();
  }

  test('a library food stays in Recent after being logged', () async {
    final porridge = meal('Овсянка');
    final bloc = await blocWith(
      diary: [intake(porridge)],
      library: [porridge],
      recipes: const [],
    );

    expect(await names(bloc), ['Овсянка']);
  });

  test('a one-off handwritten entry does not', () async {
    // The reported annoyance: Quick Add writes a fresh uuid into `code`, so
    // the row has no library twin to point at.
    final quickAdd = meal('Шаурма', code: '3f2504e0-4f89-11d3-9a0c-0305e82c3301');
    final bloc = await blocWith(
      diary: [intake(quickAdd)],
      library: const [],
      recipes: const [],
    );

    expect(await names(bloc), isEmpty);
  });

  test('a logged food deleted from the library leaves Recent too', () async {
    // The diary keeps the snapshot so the day still adds up; the list of
    // foods to log again follows the library, and the library no longer has
    // this one.
    final gone = meal('Колбаса копчёная');
    final bloc = await blocWith(
      diary: [intake(gone)],
      library: const [],
      recipes: const [],
    );

    expect(await names(bloc), isEmpty);
  });

  test('an Open Food Facts row is not filtered — it has no library twin',
      () async {
    // A scanned product is a database record, never a Quick Add result, and
    // it must stay reachable: the user has no other copy of it on device.
    final scanned = MealDBO(
      code: '3017620422003',
      name: 'Nutella',
      brands: 'Ferrero',
      thumbnailImageUrl: null,
      mainImageUrl: null,
      url: null,
      mealQuantity: null,
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: null,
      nutriments: MealNutrimentsDBO(
        energyKcal100: 539,
        carbohydrates100: 57.5,
        fat100: 30.9,
        proteins100: 6.3,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
      ),
      source: MealSourceDBO.off,
    );
    final bloc = await blocWith(
      diary: [intake(scanned)],
      library: const [],
      recipes: const [],
    );

    expect(await names(bloc), ['Nutella']);
  });

  test('order is the diary order, filtered but not resorted', () async {
    final first = meal('Первый');
    final quick = meal('Быстрый', code: '3f2504e0-4f89-11d3-9a0c-0305e82c3301');
    final second = meal('Второй');
    final bloc = await blocWith(
      diary: [intake(first), intake(quick), intake(second)],
      library: [first, second],
      recipes: const [],
    );

    expect(await names(bloc), ['Первый', 'Второй']);
  });
}

class _FakeIntakes implements GetIntakeUsecase {
  final List<IntakeEntity> recent;
  _FakeIntakes(this.recent);

  @override
  Future<List<IntakeEntity>> getRecentIntake() async => recent;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}

class _FakeConfig implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected: ${invocation.memberName}');
}
