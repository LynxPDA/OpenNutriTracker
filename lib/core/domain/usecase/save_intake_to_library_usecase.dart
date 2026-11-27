import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/utils/meal_identity.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Saves a food that was already logged into the custom-meal library.
///
/// The entry's own snapshot is the source: it carries the numbers the user
/// typed when they logged it, and those are the numbers that should come back
/// when they pick it again. Nothing about the diary entry changes.
///
/// **Why not [EditMealBloc.saveCustomMeal].** That method exists for the
/// editor, where the meal may be new, edited or renamed, and it runs three
/// steps to keep the library, the diary and the favourites consistent through
/// a rename (#1403, #1417). Here the meal is already stored and keeps its
/// identity, so there is no "previous" to move from: `previous` is null, the
/// remap is skipped by its own guard, and the favourite move — which needs a
/// before/after pair — does not apply either. Passing a fake `previous` equal
/// to the meal itself would run that machinery for nothing and risk a
/// needless rewrite of every profile's entries.
///
/// The write still goes through [CustomMealDataSource.saveCustomMeal], which
/// owns the identity rule and replaces an entry of the same barcode-or-name
/// rather than adding a second one. It runs under the tracked-day lock so a
/// profile switch cannot swap the library box mid-write.
class SaveIntakeToLibraryUsecase {
  final CustomMealDataSource _customMealDataSource;

  SaveIntakeToLibraryUsecase(this._customMealDataSource);

  Future<MealEntity> call(IntakeEntity intake) async {
    final meal = intake.meal;
    final dbo = MealDBO.fromMealEntity(meal);
    // A quick-added entry carries a generated id in `code`. That is not a
    // barcode, and the library keys a barcode-less meal by name — copying the
    // id in would give this food an identity of its own, so a second quick
    // add of the same dish would become a second library entry. That is the
    // Recent duplication bug reappearing one layer down.
    final saved = isGeneratedId(dbo.code)
        ? MealDBO(
            code: null,
            name: dbo.name,
            brands: dbo.brands,
            thumbnailImageUrl: dbo.thumbnailImageUrl,
            mainImageUrl: dbo.mainImageUrl,
            url: dbo.url,
            mealQuantity: dbo.mealQuantity,
            mealUnit: dbo.mealUnit,
            servingQuantity: dbo.servingQuantity,
            servingUnit: dbo.servingUnit,
            servingSize: dbo.servingSize,
            nutriments: dbo.nutriments,
            source: dbo.source,
            localImagePath: dbo.localImagePath,
            detailed: dbo.detailed,
            backendSource: dbo.backendSource,
            machineTranslatedName: dbo.machineTranslatedName,
            dataVersion: dbo.dataVersion,
          )
        : dbo;
    await withTrackedDayLock(() => _customMealDataSource.saveCustomMeal(saved));
    return meal;
  }
}
