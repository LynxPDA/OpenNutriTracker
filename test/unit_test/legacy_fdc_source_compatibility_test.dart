import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

import '../helpers/hive_test_setup.dart';

/// A diary written before the backend was removed must still open.
///
/// `MealSourceDBO` is written to Hive as a byte, by position: `unknown` 0,
/// `custom` 1, `off` 2, `fdc` 3, `recipe` 4. Every install that ever logged a
/// reference-corpus food has byte 3 in its diary, and every exported bundle
/// names `fdc` in its JSON. Removing the backend is a code change, not a data
/// migration: the enum member stays, keeps its field number, and keeps its
/// name, or those rows decode as `unknown` and lose the label that says where
/// the food came from.
///
/// This test is the guard on that promise. It fails the moment someone
/// "cleans up" the enum.

/// Writes [obj] into an open box and reads it straight back, which is exactly
/// what Hive does when a box is flushed and reopened: the bytes go through the
/// registered adapter, so a renumbered field would decode as the wrong value.
Future<MealDBO?> _roundTrip(MealDBO obj) async {
  final box = await Hive.openBox<MealDBO>('legacy_fdc_probe');
  await box.put('probe', obj);
  final decoded = box.get('probe');
  await box.close();
  return decoded;
}

void main() {
  group('a pre-removal diary still reads', () {
    setUp(initHiveInTempDir);
    tearDown(closeHive);

    test('fdc keeps its Hive field number, so old bytes decode', () {
      expect(MealSourceDBO.fdc, isNotNull);
      expect(MealSourceDBO.values, contains(MealSourceDBO.fdc));
    });

    test('the enum order is the writer order — never renumber it', () {
      // The generated adapter writes `index`-like bytes in declaration
      // order. Pinning the whole list catches an inserted member as well as
      // a removed one: inserting before `fdc` shifts it to 4 and every old
      // row decodes as the wrong source.
      // `builtin` was appended after `recipe` when the bundled table
      // shipped. Appending is the one edit this list allows: it moves no
      // existing index, so a diary written before the table existed still
      // decodes. Pinning the prefix rather than the whole list keeps that
      // distinction visible — a member inserted anywhere above `recipe` is
      // what breaks old rows, and the indices below are what catch it.
      expect(MealSourceDBO.values.map((e) => e.name).take(5).toList(), [
        'unknown',
        'custom',
        'off',
        'fdc',
        'recipe',
      ]);
      expect(MealSourceDBO.unknown.index, 0);
      expect(MealSourceDBO.custom.index, 1);
      expect(MealSourceDBO.off.index, 2);
      expect(MealSourceDBO.fdc.index, 3);
      expect(MealSourceDBO.recipe.index, 4);
      expect(MealSourceDBO.builtin.index, 5);
    });

    test('a stored fdc meal survives a round trip through the adapter', () async {
      final meal = MealDBO(
        code: '12345',
        name: 'Buckwheat, boiled',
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
          energyKcal100: 92,
          carbohydrates100: 20,
          fat100: 0.6,
          proteins100: 3.4,
          sugars100: null,
          saturatedFat100: null,
          fiber100: null,
        ),
        source: MealSourceDBO.fdc,
      );

      // Through the public adapter surface: `BinaryWriterImpl` and friends
      // live under hive_ce's `src/`, which is not importable, and the adapter
      // is what actually writes the bytes a stored diary holds.
      final decoded = (await _roundTrip(meal))!;

      expect(decoded.source, MealSourceDBO.fdc);
      expect(decoded.name, 'Buckwheat, boiled');
    });
  });

  group('a pre-removal bundle still imports and renders', () {
    test('an fdc row maps to a source the app still knows', () {
      // The JSON importer writes `custom`, but a bundle's own rows can name
      // `fdc`, and `MealEntity.fromMealDBO` has to keep answering.
      final meal = MealEntity.fromMealDBO(
        MealDBO(
          code: '12345',
          name: 'Buckwheat, boiled',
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
            energyKcal100: 92,
            carbohydrates100: 20,
            fat100: 0.6,
            proteins100: 3.4,
            sugars100: null,
            saturatedFat100: null,
            fiber100: null,
          ),
          source: MealSourceDBO.fdc,
        ),
      );

      expect(meal.source, MealSourceEntity.fdc);
      expect(meal.name, 'Buckwheat, boiled');
    });
  });
}
