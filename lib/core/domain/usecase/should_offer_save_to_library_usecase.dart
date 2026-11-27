import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/utils/meal_identity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Whether a logged entry is a food worth keeping, and whether it is already
/// kept.
///
/// A meal logged with "Save for next time" unticked leaves only a diary
/// snapshot (#249): the entry is in the day, but not in the library, so it
/// cannot be found or re-logged next month without retyping it. "Save to my
/// products" is the way back from that — offered on such an entry only.
///
/// Only for the user's own foods. A branded product found on Open Food Facts
/// already has a barcode, so it can be searched and found again; copying it
/// into the library would duplicate the database on the device and go stale
/// the moment the product is reformulated. A recipe has its own home.
class ShouldOfferSaveToLibraryUsecase {
  final CustomMealDataSource _customMealDataSource;

  ShouldOfferSaveToLibraryUsecase(this._customMealDataSource);

  /// True when [meal] is the user's own, one-off food that the library does
  /// not already hold.
  bool call(MealEntity meal) {
    if (meal.source != MealSourceEntity.custom) return false;
    // A custom meal with a barcode and nothing else is already identifiable;
    // the library holds it under that barcode.
    final key = mealIdentity(meal.code, meal.name);
    if (key == null) return false;
    return !_customMealDataSource
        .getAllCustomMeals()
        .any((saved) => mealIdentity(saved.code, saved.name) == key);
  }
}
