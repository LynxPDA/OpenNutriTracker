import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

/// Which copy of a one-off food Recent offers to log again.
///
/// The list is built from the snapshot each intake stored, so a food logged
/// with "Save for next time" off has no library entry behind it. Once the
/// user *does* save it — or Quick Add typed the same title earlier — two
/// records describe one food, and Recent must offer the maintained one.
/// Its numbers may have been corrected after the draft was typed; offering
/// the draft would quietly re-log the old calories.
MealDBO _meal({
  required String? code,
  required String name,
  double kcal = 100,
}) => MealDBO(
  code: code,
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
  nutriments: MealNutrimentsDBO(
    energyKcal100: kcal,
    carbohydrates100: 10,
    fat100: 2,
    proteins100: 5,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: MealSourceDBO.custom,
);

IntakeDBO _intake(String id, MealDBO meal, DateTime at) => IntakeDBO(
  id: id,
  unit: 'g',
  amount: 100,
  type: IntakeTypeDBO.lunch,
  meal: meal,
  dateTime: at,
);

void main() {
  late IntakeDataSource intakes;
  late CustomMealDataSource library;
  late GetIntakeUsecase usecase;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Hive.init('.');
    registerHiveAdaptersOnce();
    final provider = FakeHiveDBProvider(
      intakeBox: await Hive.openBox<IntakeDBO>('libwins_intake'),
      customMealBox: await Hive.openBox<MealDBO>('libwins_custom'),
      recipeBox: await Hive.openBox<RecipeDBO>('libwins_recipe'),
    );
    intakes = IntakeDataSource(provider);
    library = CustomMealDataSource(provider);
    usecase = GetIntakeUsecase(
      IntakeRepository(intakes),
      RecipeRepository(RecipeDataSource(provider)),
      library,
    );
  });

  tearDown(() async => Hive.deleteFromDisk());

  test('the library copy wins over an older draft of the same food', () async {
    await library.saveCustomMeal(_meal(
      // No barcode: the library keys these by name.
      code: null,
      name: 'Овсянка',
      kcal: 88,
    ));
    await intakes.addIntake(_intake(
      'draft',
      _meal(code: IdGenerator.getUniqueID(), name: 'Овсянка', kcal: 120),
      DateTime.utc(2025, 6, 1),
    ));

    final recent = await usecase.getRecentIntake();

    expect(recent, hasLength(1));
    expect(
      recent.single.meal.nutriments.energyKcal100,
      88,
      reason: 'the corrected library value, not the draft typed before it',
    );
  });

  test('the library copy wins even when the draft is newer', () async {
    await library.saveCustomMeal(_meal(
      code: null,
      name: 'Овсянка',
      kcal: 88,
    ));
    await intakes.addIntake(_intake(
      'newer-draft',
      _meal(
        code: IdGenerator.getUniqueID(),
        name: 'овсянка',
        kcal: 300,
      ),
      // Newer than the library entry, and spelled with a different case.
      DateTime.utc(2030, 1, 1),
    ));

    final recent = await usecase.getRecentIntake();

    expect(recent.single.meal.nutriments.energyKcal100, 88);
  });

  test('a food the library does not hold keeps its own snapshot', () async {
    await intakes.addIntake(_intake(
      'lonely',
      _meal(code: IdGenerator.getUniqueID(), name: 'Шаурма', kcal: 250),
      DateTime.utc(2025, 6, 1),
    ));

    final recent = await usecase.getRecentIntake();

    expect(recent.single.meal.nutriments.energyKcal100, 250);
  });

  test('a barcoded product is not replaced by a same-named library entry',
      () async {
    // The library entry has no barcode, the logged product does. They are
    // different foods that happen to share a name, and the logged one keeps
    // its own numbers.
    await library.saveCustomMeal(_meal(
      code: null,
      name: 'Молоко',
      kcal: 60,
    ));
    await intakes.addIntake(_intake(
      'branded',
      MealDBO(
        code: '4001234567890',
        name: 'Молоко',
        brands: 'Brand',
        thumbnailImageUrl: null,
        mainImageUrl: null,
        url: null,
        mealQuantity: '100',
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: 'g',
        servingSize: null,
        nutriments: MealNutrimentsDBO(
          energyKcal100: 42,
          carbohydrates100: 5,
          fat100: 1,
          proteins100: 3,
          sugars100: null,
          saturatedFat100: null,
          fiber100: null,
        ),
        source: MealSourceDBO.off,
      ),
      DateTime.utc(2025, 6, 1),
    ));

    final recent = await usecase.getRecentIntake();

    expect(recent.single.meal.nutriments.energyKcal100, 42);
  });
}
