import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/meal_detail/util/quick_serving_option.dart';

// Locks in what the meal-detail sheet's quick-serving chip row is meant
// to show for each shape of food — the trio of ×-multipliers when the
// backend gave us a scalable serving, the mass presets whenever the unit
// dropdown would offer grams, both together for a solid with a serving,
// and nothing at all when the food is exclusively a liquid with no
// scalable serving (so grams would be a wrong unit).
//
// The mass run used to be a single 100 g chip, which left every everyday
// portion — 50 g, 150 g, 200 g, 250 g — to the keyboard. Imperial users now
// get ounces instead of grams, from the same list.

const _nutriments = MealNutrimentsEntity(
  energyKcal100: 100,
  carbohydrates100: 10,
  fat100: 5,
  proteins100: 5,
  sugars100: 2,
  saturatedFat100: 1,
  fiber100: 1,
);

MealEntity _meal({
  double? servingQuantity,
  String? servingUnit,
  String? servingSize,
  String? mealUnit,
}) {
  return MealEntity(
    code: 'quick-serving-test',
    name: 'Test product',
    url: null,
    mealQuantity: null,
    mealUnit: mealUnit,
    servingQuantity: servingQuantity,
    servingUnit: servingUnit,
    servingSize: servingSize,
    nutriments: _nutriments,
    source: MealSourceEntity.off,
  );
}

const _gramPresets = ['50g', '100g', '150g', '200g', '250g'];

void main() {
  group('quickServingOptionsFor', () {
    test('solid food with a scalable serving offers multipliers then mass', () {
      final options = quickServingOptionsFor(
        _meal(servingQuantity: 30, servingUnit: 'g', mealUnit: 'g'),
        'g',
      );

      expect(options.map((o) => o.id).toList(), [
        'half-serving',
        'one-serving',
        'double-serving',
        ..._gramPresets,
      ]);
      expect(options.take(3).map((o) => o.label).toList(), ['½×', '1×', '2×']);
      expect(options.take(3).map((o) => o.unit).toList(), [
        'serving',
        'serving',
        'serving',
      ]);
      expect(options.take(3).map((o) => o.quantity).toList(), [0.5, 1, 2]);
      expect(options.skip(3).map((o) => o.unit).toSet(), {'g'});
      expect(options.skip(3).map((o) => o.quantity).toList(), [
        50,
        100,
        150,
        200,
        250,
      ]);
    });

    test('liquid food with a scalable serving offers only the multipliers', () {
      final options = quickServingOptionsFor(
        _meal(servingQuantity: 250, servingUnit: 'ml', mealUnit: 'ml'),
        'g',
      );

      expect(options.map((o) => o.id).toList(), [
        'half-serving',
        'one-serving',
        'double-serving',
      ]);
      expect(options.every((o) => o.unit == 'serving'), isTrue);
    });

    test('solid food without a serving still offers everyday mass presets', () {
      final options = quickServingOptionsFor(_meal(mealUnit: 'g'), 'g');

      expect(options.map((o) => o.id).toList(), _gramPresets);
      expect(options.map((o) => o.label).toList(), [
        '50 g',
        '100 g',
        '150 g',
        '200 g',
        '250 g',
      ]);
      expect(options.every((o) => o.unit == 'g'), isTrue);
      expect(options.map((o) => o.quantity).toList(), [50, 100, 150, 200, 250]);
    });

    test('imperial users get ounces instead of grams', () {
      final options = quickServingOptionsFor(
        _meal(mealUnit: 'g'),
        'g',
        usesImperialUnits: true,
        ounceUnitLabel: 'oz',
      );

      expect(options.map((o) => o.id).toList(), ['1oz', '2oz', '4oz', '8oz']);
      expect(options.map((o) => o.label).toList(), [
        '1 oz',
        '2 oz',
        '4 oz',
        '8 oz',
      ]);
      // Still stored in grams: the ounce chip is a shortcut for entering a
      // portion, not a change of the unit the app records in.
      expect(options.every((o) => o.unit == 'g'), isTrue);
    });

    test(
      'meal with neither solid nor liquid unit (e.g. gml quick-add) still '
      'gets the mass presets, mirroring the unit dropdown',
      () {
        final options = quickServingOptionsFor(_meal(mealUnit: null), 'g');

        expect(options.map((o) => o.id).toList(), _gramPresets);
      },
    );

    test('purely liquid food with no serving gets no chip row', () {
      final options = quickServingOptionsFor(_meal(mealUnit: 'ml'), 'g');

      expect(options, isEmpty);
    });

    test('gram unit label passes through so callers can localise it', () {
      final options = quickServingOptionsFor(_meal(mealUnit: 'g'), 'grams');

      expect(options.firstWhere((o) => o.id == '100g').label, '100 grams');
    });

    test('ounce unit label passes through so callers can localise it', () {
      final options = quickServingOptionsFor(
        _meal(mealUnit: 'g'),
        'g',
        usesImperialUnits: true,
        ounceUnitLabel: 'унц',
      );

      expect(options.firstWhere((o) => o.id == '2oz').label, '2 унц');
    });

    test('id values stay ASCII regardless of the localised label', () {
      // Simulates a Cyrillic gram unit (Ukrainian "г") to confirm the id used
      // for Semantics never absorbs the label's script — that identifier is
      // meant for accessibility + integration tests, not for display.
      final options = quickServingOptionsFor(
        _meal(servingQuantity: 30, mealUnit: 'g'),
        'г',
      );

      final gramChip = options.firstWhere((o) => o.id == '100g');
      expect(gramChip.label, '100 г');
    });

    test('scalableServingQuantity recovers from servingSize when quantity is '
        'missing', () {
      final options = quickServingOptionsFor(
        _meal(servingSize: '1 slice (30 g)', mealUnit: 'g'),
        'g',
      );

      expect(options.map((o) => o.id).toList(), [
        'half-serving',
        'one-serving',
        'double-serving',
        ..._gramPresets,
      ]);
    });
  });
}
