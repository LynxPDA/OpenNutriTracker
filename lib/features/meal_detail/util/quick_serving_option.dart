import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';

/// One preset a user can tap in the meal-detail sheet to jump the
/// quantity + unit inputs to a common portion without typing.
///
/// [id] is a stable ASCII slug for building `Semantics(identifier: ...)`
/// values; [label] is the visible chip text and moves with the locale.
class QuickServingOption {
  final String id;
  final double quantity;
  final String unit;
  final String label;

  const QuickServingOption({
    required this.id,
    required this.quantity,
    required this.unit,
    required this.label,
  });
}

/// Presets for [product]. Returns an empty list when the food carries no
/// serving metadata and is not measured by mass or volume, so the sheet
/// can hide the row entirely rather than show a chip that rounds to
/// nothing meaningful.
///
/// [gramUnitLabel] is passed in so this helper stays context-free.
/// [usesImperialUnits] switches the mass presets from grams to ounces, the
/// same choice the amount field and every other label on the screen follow.
List<QuickServingOption> quickServingOptionsFor(
  MealEntity product,
  String gramUnitLabel, {
  bool usesImperialUnits = false,
  String ounceUnitLabel = 'oz',
}) {
  final servingUnit = UnitDropdownItem.serving.toString();
  final gramUnit = UnitDropdownItem.g.toString();
  final options = <QuickServingOption>[];

  if (product.scalableServingQuantity != null) {
    options.addAll([
      QuickServingOption(
        id: 'half-serving',
        quantity: 0.5,
        unit: servingUnit,
        label: '½×',
      ),
      QuickServingOption(
        id: 'one-serving',
        quantity: 1,
        unit: servingUnit,
        label: '1×',
      ),
      QuickServingOption(
        id: 'double-serving',
        quantity: 2,
        unit: servingUnit,
        label: '2×',
      ),
    ]);
  }
  // Mirror the unit dropdown's gate at meal_detail_bottom_sheet.dart:167-170,
  // so quick-add custom meals (mealUnit == 'g/ml') and liquids with no
  // serving still get the mass shortcuts.
  if (product.isSolid || (!product.isLiquid && !product.isSolid)) {
    if (usesImperialUnits) {
      // Everyday portions in ounces: the imperial user types 2 oz as often
      // as the metric user types 50 g, and both were stuck at one chip.
      for (final quantity in const [1, 2, 4, 8]) {
        options.add(
          QuickServingOption(
            id: '${quantity}oz',
            quantity: quantity.toDouble(),
            unit: gramUnit,
            label: '$quantity $ounceUnitLabel',
          ),
        );
      }
    } else {
      for (final quantity in const [50, 100, 150, 200, 250]) {
        options.add(
          QuickServingOption(
            id: '${quantity}g',
            quantity: quantity.toDouble(),
            unit: gramUnit,
            label: '$quantity $gramUnitLabel',
          ),
        );
      }
    }
  }
  return options;
}
