import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

/// A one-off food must not become a new row every time it is logged again.
///
/// Quick Add stores a fresh UUID in `meal.code` for every entry
/// (`quick_add_sheet.dart`), and both the Recent list and the search dedupe
/// on `code ?? name`. Five "Шаурма" quick adds were therefore five cards, and
/// none of them merged with a saved "Шаурма" in the library — even though all
/// six are the same food to the person who typed it.
///
/// The identity a user recognises is the barcode, or failing that the name.
/// A generated id is an implementation detail and must not be one.
MealDBO _meal({
  required String? code,
  required String name,
  required MealSourceDBO source,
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
  source: source,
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
  group('recent entries of a one-off food stay one row', () {
    late Box<IntakeDBO> box;
    late Box<MealDBO> libraryBox;
    late IntakeDataSource dataSource;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      Hive.init('.');
      registerHiveAdaptersOnce();
    });

    setUp(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      box = await Hive.openBox<IntakeDBO>('recent_quick_add_$suffix');
      libraryBox = await Hive.openBox<MealDBO>('recent_quick_add_lib_$suffix');
      dataSource = IntakeDataSource(
        FakeHiveDBProvider(intakeBox: box, customMealBox: libraryBox),
      );
    });

    tearDown(() async {
      await box.deleteFromDisk();
      await libraryBox.deleteFromDisk();
    });

    test('five quick adds of the same dish are one recent row', () async {
      // Exactly what Quick Add writes: a fresh generated id each time and the
      // same typed title.
      await box.addAll([
        for (var day = 1; day <= 5; day++)
          _intake(
            'qa$day',
            _meal(
              code: IdGenerator.getUniqueID(),
              name: 'Шаурма',
              source: MealSourceDBO.custom,
            ),
            DateTime.utc(2025, 1, day),
          ),
      ]);

      final recent = await dataSource.getRecentlyAddedIntake();

      expect(recent, hasLength(1));
      // The newest, because that is the copy the person last ate.
      expect(recent.single.id, 'qa5');
    });

    test('the newest copy is kept, not the first seen', () async {
      await box.addAll([
        _intake(
          'older',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'Шаурма',
            source: MealSourceDBO.custom,
            kcal: 100,
          ),
          DateTime.utc(2025, 3, 1),
        ),
        _intake(
          'newer',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'Шаурма',
            source: MealSourceDBO.custom,
            kcal: 250,
          ),
          DateTime.utc(2025, 3, 9),
        ),
      ]);

      final recent = await dataSource.getRecentlyAddedIntake();

      expect(recent.single.id, 'newer');
      expect(recent.single.meal.nutriments.energyKcal100, 250);
    });

    test('a saved product beats a quick-added draft of the same name', () async {
      // The library copy is the one the user maintains: they may have fixed
      // its calories. A draft typed weeks ago must not shadow it.
      await box.addAll([
        _intake(
          'draft',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'Овсянка',
            source: MealSourceDBO.custom,
            kcal: 120,
          ),
          DateTime.utc(2025, 6, 1),
        ),
        _intake(
          'saved',
          _meal(
            code: 'b7d5c9e1-0000-4000-8000-000000000001',
            name: 'Овсянка',
            source: MealSourceDBO.custom,
            kcal: 88,
          ),
          DateTime.utc(2025, 1, 1),
        ),
      ]);
      // The library is what makes this one "saved": both ids are UUIDs, so
      // nothing about the entries alone tells a draft from a stored meal.
      await libraryBox.add(
        _meal(
          code: 'b7d5c9e1-0000-4000-8000-000000000001',
          name: 'Овсянка',
          source: MealSourceDBO.custom,
          kcal: 88,
        ),
      );

      final recent = await dataSource.getRecentlyAddedIntake();

      expect(recent, hasLength(1));
      expect(recent.single.id, 'saved');
      expect(recent.single.meal.nutriments.energyKcal100, 88);
    });

    test('case and ё-do not split one food into two', () async {
      await box.addAll([
        _intake(
          'a',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'Колбаса копчёная',
            source: MealSourceDBO.custom,
          ),
          DateTime.utc(2025, 1, 1),
        ),
        _intake(
          'b',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'колбаса копченая',
            source: MealSourceDBO.custom,
          ),
          DateTime.utc(2025, 2, 1),
        ),
      ]);

      final recent = await dataSource.getRecentlyAddedIntake();

      expect(recent, hasLength(1));
      expect(recent.single.id, 'b');
    });

    test('a real barcode still separates two products of one name', () async {
      // The opposite failure: two different branded products that happen to
      // share a name must stay apart. Only entries with no barcode fold.
      await box.addAll([
        _intake(
          'brandA',
          _meal(
            code: '4001234567890',
            name: 'Молоко',
            source: MealSourceDBO.off,
          ),
          DateTime.utc(2025, 1, 1),
        ),
        _intake(
          'brandB',
          _meal(
            code: '4009876543210',
            name: 'Молоко',
            source: MealSourceDBO.off,
          ),
          DateTime.utc(2025, 1, 2),
        ),
      ]);

      final recent = await dataSource.getRecentlyAddedIntake();

      expect(recent.map((i) => i.id), containsAll(['brandA', 'brandB']));
    });

    test('two barcode-less library entries with different names stay apart',
        () async {
      await box.addAll([
        _intake(
          'soup',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'Борщ',
            source: MealSourceDBO.custom,
          ),
          DateTime.utc(2025, 1, 1),
        ),
        _intake(
          'salad',
          _meal(
            code: IdGenerator.getUniqueID(),
            name: 'Оливье',
            source: MealSourceDBO.custom,
          ),
          DateTime.utc(2025, 1, 2),
        ),
      ]);

      final recent = await dataSource.getRecentlyAddedIntake();

      expect(
        recent.map((i) => i.meal.name),
        containsAll(['Борщ', 'Оливье']),
      );
    });
  });
}
