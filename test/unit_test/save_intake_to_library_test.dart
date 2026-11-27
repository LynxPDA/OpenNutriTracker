import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/save_intake_to_library_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/should_offer_save_to_library_usecase.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

/// "Save to my products" is offered only where it helps.
///
/// A meal logged with "Save for next time" unticked leaves just a diary
/// snapshot (#249): it cannot be found or re-logged without retyping it. That
/// is the entry this feature is for. Anything else already has a home — a
/// branded product has a barcode and can be searched again, a recipe lives in
/// the Recipes tab, and a food already in the library is already there.
MealEntity _meal({
  required String? code,
  required String name,
  MealSourceEntity source = MealSourceEntity.custom,
  double kcal = 100,
}) => MealEntity(
  code: code,
  name: name,
  brands: null,
  url: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: kcal,
    carbohydrates100: 10,
    fat100: 2,
    proteins100: 5,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: source,
);

IntakeEntity _intake(MealEntity meal) => IntakeEntity(
  id: 'i1',
  unit: 'g',
  amount: 100,
  type: IntakeTypeEntity.lunch,
  meal: meal,
  dateTime: DateTime.utc(2025, 5, 1),
);

void main() {
  late CustomMealDataSource library;
  late ShouldOfferSaveToLibraryUsecase shouldOffer;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Hive.init('.');
    registerHiveAdaptersOnce();
    library = CustomMealDataSource(
      FakeHiveDBProvider(
        customMealBox: await Hive.openBox<MealDBO>('offer_save_custom'),
      ),
    );
    shouldOffer = ShouldOfferSaveToLibraryUsecase(library);
  });

  tearDown(() async => Hive.deleteFromDisk());

  group('offered only for a one-off food of the user\'s own', () {
    test('a one-off custom entry not in the library is offered', () {
      final meal = _meal(code: IdGenerator.getUniqueID(), name: 'Шаурма');

      expect(shouldOffer(meal), isTrue);
    });

    test('a food already in the library is not offered again', () async {
      await library.saveCustomMeal(
        MealDBO.fromMealEntity(_meal(code: null, name: 'Овсянка')),
      );

      // A later quick add of the same food, with a generated id.
      final later = _meal(code: IdGenerator.getUniqueID(), name: 'Овсянка');

      expect(shouldOffer(later), isFalse);
    });

    test('an Open Food Facts product is never offered', () {
      // It has a barcode, so it can be searched again; copying it would
      // duplicate the database and go stale on reformulation.
      final branded = _meal(
        code: '4001234567890',
        name: 'Молоко',
        source: MealSourceEntity.off,
      );

      expect(shouldOffer(branded), isFalse);
    });

    test('a recipe is never offered', () {
      final recipe = _meal(
        code: 'recipe-uuid',
        name: 'Борщ',
        source: MealSourceEntity.recipe,
      );

      expect(shouldOffer(recipe), isFalse);
    });

    test('a nameless meal is not offered', () {
      final nameless = _meal(code: null, name: '');

      expect(shouldOffer(nameless), isFalse);
    });
  });

  group('saving an entry puts it in the library as it was logged', () {
    late SaveIntakeToLibraryUsecase save;

    setUp(() => save = SaveIntakeToLibraryUsecase(library));

    test('the entry\'s own numbers are what the library gets', () async {
      final meal = _meal(
        code: IdGenerator.getUniqueID(),
        name: 'Шаурма',
        kcal: 254,
      );

      await save(_intake(meal));

      final saved = library.getAllCustomMeals();
      expect(saved, hasLength(1));
      expect(saved.single.name, 'Шаурма');
      expect(saved.single.nutriments.energyKcal100, 254);
    });

    test('saving twice leaves one entry, not two', () async {
      // The use case is reachable from a dialog that can be reopened; the
      // library's identity rule must keep that idempotent.
      final meal = _meal(code: IdGenerator.getUniqueID(), name: 'Шаурма');

      await save(_intake(meal));
      await save(_intake(meal));

      expect(library.getAllCustomMeals(), hasLength(1));
    });

    test('a generated id does not become the library key', () async {
      // The library keys a barcode-less meal by name (saveCustomMeal). If
      // the generated id leaked in as a barcode, two quick adds of one dish
      // would be two library entries again — the bug this feature must not
      // reintroduce.
      await save(
        _intake(_meal(code: IdGenerator.getUniqueID(), name: 'Шаурма')),
      );

      expect(library.getAllCustomMeals().single.code, isNull);
    });
  });
}
