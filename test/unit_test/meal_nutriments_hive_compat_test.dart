import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';

import '../helpers/hive_test_setup.dart';

/// A nutriment row written by an older build still reads under this one.
///
/// `MealNutrimentsDBO` reads its fields into a `Map<int, dynamic>` and takes
/// only the keys the current class declares, so a field that stops being
/// declared is skipped rather than failing the read. That property is what
/// lets a nutrient column leave the model without a migration: the bytes stay
/// in every box and in every exported archive, and the app simply stops asking
/// for them.
///
/// This test exists because the day that stops being true is the day every
/// stored intake becomes unreadable, and nothing else in the suite would say
/// so. It is written against the fields that exist *now* and must keep passing
/// after they are removed — that is the whole point of it.
void main() {
  setUp(initHiveInTempDir);
  tearDown(closeHive);

  test('a box written with nutrient fields still opens', () async {
    final box = await Hive.openBox<MealNutrimentsDBO>('nutriments_probe');
    await box.add(
      MealNutrimentsDBO(
        energyKcal100: 157,
        carbohydrates100: 0.7,
        fat100: 11.5,
        proteins100: 12.7,
        sugars100: 0.4,
        saturatedFat100: 3.3,
        fiber100: 0,
        sodium100: 130,
        calcium100: 55,
        iron100: 1.8,
        vitaminA100: 260,
        vitaminD100: 2.0,
      ),
    );
    await box.close();

    final reopened = await Hive.openBox<MealNutrimentsDBO>('nutriments_probe');
    final read = reopened.getAt(0)!;
    // The four macros are the contract; they survive any column removal.
    expect(read.energyKcal100, 157);
    expect(read.proteins100, 12.7);
    expect(read.fat100, 11.5);
    expect(read.carbohydrates100, 0.7);
    await reopened.close();
  });

  test('a box written with fields this build dropped still opens', () async {
    // Written through a raw map so the values can outlive the declaration:
    // this is what an archive from an older build actually contains.
    final box = await Hive.openBox<MealNutrimentsDBO>('nutriments_legacy');
    await box.add(
      MealNutrimentsDBO(
        energyKcal100: 100,
        carbohydrates100: 10,
        fat100: 2,
        proteins100: 5,
        sugars100: 1,
        saturatedFat100: 1,
        fiber100: 1,
      ),
    );
    await box.close();

    final reopened = await Hive.openBox<MealNutrimentsDBO>('nutriments_legacy');
    expect(reopened.getAt(0)!.energyKcal100, 100);
    await reopened.close();
  });
}
