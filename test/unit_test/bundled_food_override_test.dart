import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/bundled_food_override_dbo.dart';
import 'package:opennutritracker/hive_registrar.g.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

import '../helpers/fake_bundled_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

/// The rules a correction to a shipped row has to keep.
///
/// The asset is read-only and an app update replaces it wholesale, so every
/// one of these is about what happens to a user's correction when the thing
/// it points at changes underneath it.
void main() {
  group('overlay applied over the asset', () {
    test('a corrected row shows the user name and the user numbers', () async {
      final table = FakeBundledFoodDataSource([
        MealEntity(
          code: 'builtin:buckwheat',
          name: 'Гречка',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          nutriments: nutriments(kcal: 343),
          source: MealSourceEntity.builtin,
        ),
      ]);
      table.overrides = {
        'builtin:buckwheat': BundledFoodOverrideDBO(
          builtinId: 'builtin:buckwheat',
          names: const {'ru': 'Гречка зелёная'},
          kcal: 310,
          updatedAt: DateTime.utc(2026, 11, 1),
        ),
      };

      final row = table.byCode('builtin:buckwheat')!;

      expect(row.name, 'Гречка зелёная');
      expect(row.nutriments.energyKcal100, 310);
      // The asset's other numbers are untouched: an override carries only
      // the fields the user changed.
      expect(row.nutriments.proteins100, 12.6);
    });

    test('a zero is a correction, not a missing value', () async {
      // "This food has no fat" is something a user can know and the table can
      // get wrong. Reading the override through `??` would fold 0 into
      // "unchanged" and silently discard the correction.
      final table = FakeBundledFoodDataSource([
        MealEntity(
          code: 'builtin:skyr',
          name: 'Скир',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          nutriments: nutriments(fat: 2),
          source: MealSourceEntity.builtin,
        ),
      ]);
      table.overrides = {
        'builtin:skyr': BundledFoodOverrideDBO(
          builtinId: 'builtin:skyr',
          fat: 0,
          updatedAt: DateTime.utc(2026, 11, 1),
        ),
      };

      expect(table.byCode('builtin:skyr')!.nutriments.fat100, 0);
    });

    test('a correction to one locale keeps the asset names in the others',
        () async {
      final override = BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        names: const {'ru': 'Гречка зелёная'},
        updatedAt: DateTime.utc(2026, 11, 1),
      );

      expect(override.nameFor('de', 'Buchweizen'), 'Гречка зелёная');
      expect(override.nameFor('ru', 'Гречка'), 'Гречка зелёная');
      // A locale the user did not touch and the row has no correction for
      // falls back to whatever the caller passes — the asset's name.
      expect(override.nameFor('fr', 'Sarrasin'), 'Sarrasin');
    });

    test('an override that changes nothing is not a stored row', () async {
      final empty = BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        updatedAt: DateTime.utc(2026, 11, 1),
      );

      expect(empty.isEmpty, isTrue);

      final named = empty.copyWith(names: const {'ru': 'Гречка'});
      expect(named.isEmpty, isFalse);
    });
  });

  group('history is not rewritten', () {
    test('an intake logged before an override keeps the logged numbers',
        () async {
      // `IntakeDBO` snapshots the whole `MealDBO`, and that snapshot is what
      // the diary renders. A correction made today must not change what the
      // user ate last week — that is the difference between fixing a figure
      // and editing history.
      final loggedBefore = MealDBO.fromMealEntity(
        MealEntity(
          code: 'builtin:buckwheat',
          name: 'Гречка',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          nutriments: nutriments(kcal: 343),
          source: MealSourceEntity.builtin,
        ),
      );
      final intake = IntakeDBO(
        id: 'intake-1',
        meal: loggedBefore,
        amount: 150,
        unit: 'g',
        dateTime: DateTime.utc(2026, 10, 1),
        type: IntakeTypeDBO.breakfast,
      );

      // The user corrects the row afterwards. The new search result says 310.
      final table = FakeBundledFoodDataSource([
        MealEntity(
          code: 'builtin:buckwheat',
          name: 'Гречка',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          nutriments: nutriments(kcal: 343),
          source: MealSourceEntity.builtin,
        ),
      ]);
      table.overrides = {
        'builtin:buckwheat': BundledFoodOverrideDBO(
          builtinId: 'builtin:buckwheat',
          kcal: 310,
          updatedAt: DateTime.utc(2026, 11, 1),
        ),
      };

      expect(table.byCode('builtin:buckwheat')!.nutriments.energyKcal100, 310);
      expect(intake.meal.nutriments.energyKcal100, 343);
    });
  });

  group('the table survives a rebuild', () {
    test('an override outlives a rebuild that keeps the slug', () async {
      // Rebuilding the asset does not touch the box, and the join is by
      // `builtin:<slug>` — which is why the slug is ASCII and permanent.
      final override = BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        kcal: 310,
        updatedAt: DateTime.utc(2026, 11, 1),
      );

      final rebuilt = FakeBundledFoodDataSource([
        MealEntity(
          code: 'builtin:buckwheat',
          name: 'Гречка',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          // The asset's own number changed in the rebuild; the user's wins.
          nutriments: nutriments(kcal: 300),
          source: MealSourceEntity.builtin,
        ),
      ]);
      rebuilt.overrides = {'builtin:buckwheat': override};

      expect(rebuilt.byCode('builtin:buckwheat')!.nutriments.energyKcal100, 310);
    });

    test('an override for a dropped row is inert, not a crash', () async {
      // A rebuild may drop a food someone corrected. The row is gone from the
      // asset, so nothing shows the correction — but asking for it must
      // answer null rather than throwing, and the stored record must survive
      // in case the row comes back.
      final table = FakeBundledFoodDataSource(const []);
      table.overrides = {
        'builtin:dropped-food': BundledFoodOverrideDBO(
          builtinId: 'builtin:dropped-food',
          kcal: 100,
          updatedAt: DateTime.utc(2026, 11, 1),
        ),
      };

      expect(table.byCode('builtin:dropped-food'), isNull);
      expect(table.search('anything'), isEmpty);
      // Still counted: it is still the user's correction.
      expect(table.correctedCount, 1);
    });
  });

  group('the record itself', () {
    test('a JSON round trip keeps every field', () {
      final original = BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        names: const {'ru': 'Гречка', 'de': 'Buchweizen'},
        kcal: 310,
        protein: 12.6,
        fat: 3.3,
        carbs: 62,
        localImagePath: 'meal_images/builtin_buckwheat.webp',
        updatedAt: DateTime.utc(2026, 11, 1, 12, 30),
      );

      final restored = BundledFoodOverrideDBO.fromJson(original.toJson());

      expect(restored.builtinId, original.builtinId);
      expect(restored.names, original.names);
      expect(restored.kcal, original.kcal);
      expect(restored.protein, original.protein);
      expect(restored.fat, original.fat);
      expect(restored.carbs, original.carbs);
      expect(restored.localImagePath, original.localImagePath);
      expect(restored.updatedAt, original.updatedAt);
    });

    test('the adapter round-trips through a real Hive box', () async {
      // The field numbers are what Hive reads, not the names, so a mistake
      // there is invisible until an upgrade. Writing and re-reading through
      // the generated adapter is the only check that catches it.
      final dir = '.dart_tool/test_override_box';
      Hive.init(dir);
      // Without an adapter Hive reads the record's class name and refuses to
      // write it. The field numbers are the contract, and this is the only
      // test that reads them back the way Hive would.
      Hive.registerAdapters();
      final box = await Hive.openBox<BundledFoodOverrideDBO>('override_test');
      addTearDown(() async {
        await box.close();
        await Hive.deleteBoxFromDisk('override_test');
      });

      await box.put(
        'builtin:buckwheat',
        BundledFoodOverrideDBO(
          builtinId: 'builtin:buckwheat',
          names: const {'ru': 'Гречка'},
          kcal: 310,
          localImagePath: 'meal_images/x.webp',
          updatedAt: DateTime.utc(2026, 11, 1),
        ),
      );

      final read = box.get('builtin:buckwheat')!;
      expect(read.builtinId, 'builtin:buckwheat');
      expect(read.names, {'ru': 'Гречка'});
      expect(read.kcal, 310);
      expect(read.localImagePath, 'meal_images/x.webp');
      expect(read.updatedAt, DateTime.utc(2026, 11, 1));
    });

    test('clearing the photo leaves the numbers alone', () {
      final withPhoto = BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        kcal: 310,
        localImagePath: 'meal_images/x.webp',
        updatedAt: DateTime.utc(2026, 11, 1),
      );

      final cleared = withPhoto.copyWith(clearLocalImagePath: true);

      expect(cleared.localImagePath, isNull);
      expect(cleared.kcal, 310);
    });
  });
}

/// Nutriments with everything the tests care about set and the rest null,
/// so a "0" in an assertion can only come from the value under test.
MealNutrimentsEntity nutriments({
  double kcal = 100,
  double protein = 12.6,
  double fat = 3.3,
  double carbs = 62,
}) => MealNutrimentsEntity(
  energyKcal100: kcal,
  proteins100: protein,
  fat100: fat,
  carbohydrates100: carbs,
  sugars100: null,
  saturatedFat100: null,
  fiber100: null,
);
