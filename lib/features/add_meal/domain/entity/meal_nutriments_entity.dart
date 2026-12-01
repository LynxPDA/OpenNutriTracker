import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/features/add_meal/data/dto/fdc/fdc_const.dart';
import 'package:opennutritracker/features/add_meal/data/dto/fdc/fdc_food_nutriment_dto.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_nutriments_dto.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_food_dto.dart';

class MealNutrimentsEntity extends Equatable {
  final double? energyKcal100;

  final double? carbohydrates100;
  final double? fat100;
  final double? proteins100;
  final double? sugars100;
  final double? saturatedFat100;
  final double? fiber100;

  double? get energyPerUnit => _getValuePerUnit(energyKcal100);

  double? get carbohydratesPerUnit => _getValuePerUnit(carbohydrates100);

  double? get fatPerUnit => _getValuePerUnit(fat100);

  double? get proteinsPerUnit => _getValuePerUnit(proteins100);

  const MealNutrimentsEntity({
    required this.energyKcal100,
    required this.carbohydrates100,
    required this.fat100,
    required this.proteins100,
    required this.sugars100,
    required this.saturatedFat100,
    required this.fiber100,
  });

  factory MealNutrimentsEntity.empty() => const MealNutrimentsEntity(
        energyKcal100: null,
        carbohydrates100: null,
        fat100: null,
        proteins100: null,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
      );

  /// Stored values that are NaN or infinite read back as null ("unknown").
  /// A custom meal saved with a base quantity of 0 was stored that way
  /// (#1254); read through unchanged, one such row turned every total it
  /// fed into NaN and threw in the widgets that round those totals.
  factory MealNutrimentsEntity.fromMealNutrimentsDBO(
    MealNutrimentsDBO nutriments,
  ) {
    double? finite(double? value) =>
        value != null && value.isFinite ? value : null;
    return MealNutrimentsEntity(
      energyKcal100: finite(nutriments.energyKcal100),
      carbohydrates100: finite(nutriments.carbohydrates100),
      fat100: finite(nutriments.fat100),
      proteins100: finite(nutriments.proteins100),
      sugars100: finite(nutriments.sugars100),
      saturatedFat100: finite(nutriments.saturatedFat100),
      fiber100: finite(nutriments.fiber100),
    );
  }

  factory MealNutrimentsEntity.fromOffNutriments(
    OFFProductNutrimentsDTO? offNutriments,
  ) {
    if (offNutriments == null) return MealNutrimentsEntity.empty();

    // 1. OFF product nutriments can either be String, int, double or null
    // 2. Extension function asDoubleOrNull does not work on a dynamic data
    // type, so cast to it Object?
    //
    // `energy-kcal_100g` is what a product page shows in kilocalories, but it
    // is derived: a contributor who typed only the kilojoule figure from the
    // label leaves it absent. Falling back to that figure keeps the food
    // loggable, and 1 kcal = 4.184 kJ is the conversion the label itself
    // uses — the alternative was telling the user the product has no energy.
    final kcal = (offNutriments.energy_kcal_100g as Object?).asDoubleOrNull();
    final kj = (offNutriments.energy_kj_100g as Object?).asDoubleOrNull();
    final energyKcal = kcal ?? (kj == null ? null : kj / 4.184);

    return MealNutrimentsEntity(
      energyKcal100: energyKcal,
      carbohydrates100:
          (offNutriments.carbohydrates_100g as Object?).asDoubleOrNull(),
      fat100: (offNutriments.fat_100g as Object?).asDoubleOrNull(),
      proteins100: (offNutriments.proteins_100g as Object?).asDoubleOrNull(),
      sugars100: (offNutriments.sugars_100g as Object?).asDoubleOrNull(),
      saturatedFat100:
          (offNutriments.saturated_fat_100g as Object?).asDoubleOrNull(),
      fiber100: (offNutriments.fiber_100g as Object?).asDoubleOrNull(),

    );
  }

  /// Nutrients from the Supabase `food_summary` view. The view already
  /// pivots the canonical per-100g nutrient rows into flat columns in the
  /// app's units, so this is a straight field-for-field copy.
  factory MealNutrimentsEntity.fromSpFoodSummary(SpFoodDTO food) {
    return MealNutrimentsEntity(
      energyKcal100: food.energyKcal100,
      carbohydrates100: food.carbohydrates100,
      fat100: food.fat100,
      proteins100: food.proteins100,
      sugars100: food.sugars100,
      saturatedFat100: food.saturatedFat100,
      fiber100: food.fiber100,
    );
  }

  factory MealNutrimentsEntity.fromFDCNutriments(
    List<FDCFoodNutrimentDTO> fdcNutriment,
  ) {
    double? fdcAmount(int nutrientId) => fdcNutriment
        .firstWhereOrNull((nutriment) => nutriment.nutrientId == nutrientId)
        ?.amount;

    // FDC Food nutriments can have different values for Energy [Energy,
    // Energy (Atwater General Factors), Energy (Atwater Specific Factors)].
    // Prefer the most-precise Atwater value; fall back to raw total last.
    final energyTotal = fdcAmount(FDCConst.fdcKcalAtwaterSpecificId) ??
        fdcAmount(FDCConst.fdcKcalAtwaterGeneralId) ??
        fdcAmount(FDCConst.fdcTotalKcalId);

    return MealNutrimentsEntity(
      energyKcal100: energyTotal,
      carbohydrates100: fdcAmount(FDCConst.fdcTotalCarbsId),
      fat100: fdcAmount(FDCConst.fdcTotalFatId),
      proteins100: fdcAmount(FDCConst.fdcTotalProteinsId),
      sugars100: fdcAmount(FDCConst.fdcTotalSugarId),
      saturatedFat100: fdcAmount(FDCConst.fdcTotalSaturatedFatId),
      fiber100: fdcAmount(FDCConst.fdcTotalDietaryFiberId),
      // #237: Extended lipid profile
      // #237: Minerals
      // #237: Vitamins
    );
  }

  static double? _getValuePerUnit(double? valuePer100) {
    if (valuePer100 != null) {
      return valuePer100 / 100;
    } else {
      return null;
    }
  }

  @override
  List<Object?> get props => [
        energyKcal100,
        carbohydrates100,
        fat100,
        proteins100,
      ];
}

/// Outcome of running the three physical-plausibility checks against a
/// [MealNutrimentsEntity] parsed from a remote source (FDC via Supabase, OFF,
/// or the direct FDC API). When [isConsistent] is false, [failureReason]
/// names the first rule that tripped — that is the value to attach to a
/// Sentry breadcrumb so we can spot systematic upstream problems.
///
/// The rules come from issue #222 and are deliberately conservative: they
/// only fire on data that is physically impossible on a 100g basis, so a
/// borderline-noisy-but-plausible item is left alone.
class NutrimentsValidationResult {
  final bool isConsistent;
  final String? failureReason;

  const NutrimentsValidationResult.ok()
      : isConsistent = true,
        failureReason = null;

  const NutrimentsValidationResult.failed(this.failureReason)
      : isConsistent = false;
}

/// Tolerance applied to weight-summation and subset-of comparisons. Source
/// data is typically rounded to 0.1g or 1g, and the per-nutrient values do
/// not always sum exactly; a small slack keeps us from dropping items that
/// are merely noisy rather than corrupt.
const double _nutrimentsValidationToleranceG = 1.0;

/// Returns true when [nutriments] passes the three physical-plausibility
/// rules from issue #222:
///
///   1. `sugars100 <= carbohydrates100` (sugars are a subset of carbs)
///   2. `saturatedFat100 <= fat100` (sat fat is a subset of total fat)
///   3. `carbohydrates100 + fat100 + proteins100 <= 100g` (per-100g basis)
///
/// A null on either side of a comparison skips the rule (we cannot prove a
/// violation without both values). A small tolerance absorbs rounding from
/// the source.
///
/// Convenience wrapper around [validateNutriments] for callers that only
/// need the pass/fail bit.
bool isNutrimentsConsistent(MealNutrimentsEntity nutriments) =>
    validateNutriments(nutriments).isConsistent;

/// Full validation result. Use this when you need the failing rule name —
/// for example, to log a Sentry breadcrumb at the call site that dropped the
/// item from search results.
NutrimentsValidationResult validateNutriments(MealNutrimentsEntity nutriments) {
  final sugars = nutriments.sugars100;
  final carbs = nutriments.carbohydrates100;
  if (sugars != null && carbs != null && sugars > carbs + _nutrimentsValidationToleranceG) {
    return const NutrimentsValidationResult.failed('sugars_exceed_carbs');
  }

  final satFat = nutriments.saturatedFat100;
  final fat = nutriments.fat100;
  if (satFat != null && fat != null && satFat > fat + _nutrimentsValidationToleranceG) {
    return const NutrimentsValidationResult.failed('saturated_fat_exceeds_total_fat');
  }

  // Per-100g basis: the weight-bearing macros (carbs + fat + protein) cannot
  // sum to more than 100g. Fibre is intentionally excluded because it is
  // typically already inside the carbohydrate total in both FDC and OFF
  // accounting, so adding it would double-count. Micronutrients are in
  // mg/µg so they do not enter the sum.
  final protein = nutriments.proteins100;
  final macroSum = (carbs ?? 0) + (fat ?? 0) + (protein ?? 0);
  if (macroSum > 100 + _nutrimentsValidationToleranceG) {
    return const NutrimentsValidationResult.failed('macros_exceed_100g');
  }

  return const NutrimentsValidationResult.ok();
}

/// Maximum relative gap between declared and Atwater-computed energy before a
/// product is treated as data-incoherent for ranking. Deliberately generous:
/// across a sample of ~700 Open Food Facts products the legitimate noise floor
/// (energy/macro rounding, food-specific Atwater factors, the EU/US fibre-in-
/// carbs convention) reaches ~10-15%, while genuine data errors are gross
/// (77% to >20000%). 25% sits in the empty gap between the two, so it demotes
/// real errors without penalising correctly-entered data.
const double atwaterEnergyTolerance = 0.25;

/// Relative difference between the declared energy and the energy implied by
/// the macros via the general Atwater factors (carbs 4, protein 4, fat 9
/// kcal/g). Fibre is not added separately for the same reason the macro-sum
/// check omits it — it is already inside the carbohydrate total here.
///
/// Returns null when there is nothing to judge (no declared kcal, or none of
/// the three macros present); callers should treat null as "no opinion" rather
/// than as inconsistent, so products with sparse data are ranked on the other
/// signals instead of being penalised.
double? atwaterEnergyRelativeError(MealNutrimentsEntity nutriments) {
  final energy = nutriments.energyKcal100;
  if (energy == null || energy <= 0) return null;
  final carbs = nutriments.carbohydrates100;
  final fat = nutriments.fat100;
  final protein = nutriments.proteins100;
  if (carbs == null && fat == null && protein == null) return null;

  final computed = 4 * (carbs ?? 0) + 4 * (protein ?? 0) + 9 * (fat ?? 0);
  return (energy - computed).abs() / energy;
}

/// True when a product's declared energy is coherent with its macros (within
/// [atwaterEnergyTolerance]) or cannot be judged. False only for products that
/// are computable AND diverge beyond the tolerance — the gross-error outliers.
bool isAtwaterConsistent(MealNutrimentsEntity nutriments) {
  final error = atwaterEnergyRelativeError(nutriments);
  return error == null || error <= atwaterEnergyTolerance;
}
