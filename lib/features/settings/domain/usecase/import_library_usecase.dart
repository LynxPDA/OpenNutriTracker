import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/utils/export_write_verifier.dart';
import 'package:opennutritracker/core/utils/off_micronutrient_repair.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';

/// What a library import did, counted rather than summarised into a string:
/// the dialog needs each number, and a test needs to tell "skipped two
/// recipes that were already there" apart from "imported nothing".
class LibraryImportResult {
  final int mealsAdded;
  final int mealsSkipped;
  final int recipesAdded;
  final int recipesSkipped;

  const LibraryImportResult({
    this.mealsAdded = 0,
    this.mealsSkipped = 0,
    this.recipesAdded = 0,
    this.recipesSkipped = 0,
  });

  bool get isEmpty =>
      mealsAdded == 0 &&
      mealsSkipped == 0 &&
      recipesAdded == 0 &&
      recipesSkipped == 0;
}

/// Reads a bundle written by `ExportLibraryUsecase` — or a full backup — and
/// fills the product and recipe libraries from it.
///
/// Two deliberate differences from the diary-facing importers:
///
///  * **Nothing is written to the diary.** `ImportMealsJsonUsecase` exists to
///    log a pasted meal as eaten today; that is the wrong verb for receiving
///    someone's library. Everything here lands in a library and stays there
///    until the user logs it themselves.
///  * **A name already in the library wins.** `saveCustomMeal` overwrites an
///    entry whose name matches, which is right for a re-import of your own
///    backup and wrong for a friend's: their "Oatmeal" would silently replace
///    yours, with their calories. Conflict entries are skipped and counted so
///    the dialog can say so.
///
/// Recipes dedupe on their uuid, so two people's recipes never collide; a
/// recipe already present is skipped rather than duplicated.
class ImportLibraryUsecase {
  final RecipeRepository _recipeRepository;
  final CustomMealDataSource _customMealDataSource;

  ImportLibraryUsecase(this._recipeRepository, this._customMealDataSource);

  Future<LibraryImportResult> importLibrary() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (picked == null) return const LibraryImportResult();
    final path = picked.path;
    if (path == null) {
      throw const ExportImportFailure(
        ExportImportFailureReason.unreadableOrWrongFormat,
        'Selected file has no contents',
      );
    }
    return importFromZipBytes(await File(path).readAsBytes());
  }

  /// The half that can run in a test: everything after the file is in memory.
  Future<LibraryImportResult> importFromZipBytes(List<int> bytes) async {
    final Archive archive;
    try {
      final decoded = ZipDecoder().decodeBytes(bytes);
      archive = decoded;
    } catch (e) {
      throw ExportImportFailure(
        ExportImportFailureReason.unreadableOrWrongFormat,
        'Not a zip file: $e',
      );
    }

    final recipeFile = _findFile(archive, 'user_recipes.json');
    final mealFile = _findFile(archive, 'custom_meals.json');
    if (recipeFile == null && mealFile == null) {
      throw const ExportImportFailure(
        ExportImportFailureReason.unreadableOrWrongFormat,
        'The archive carries neither user_recipes.json nor custom_meals.json',
      );
    }

    final importedRecipes = recipeFile == null
        ? const <RecipeDBO>[]
        : _decode(recipeFile, RecipeDBO.fromJson, 'user_recipes.json')
              .map(OffMicronutrientRepair.repairRecipe)
              .toList();
    final importedMeals = mealFile == null
        ? const <MealDBO>[]
        : _decode(mealFile, MealDBO.fromJson, 'custom_meals.json')
              .map(OffMicronutrientRepair.repairMeal)
              .toList();

    var mealsAdded = 0;
    var mealsSkipped = 0;
    var recipesAdded = 0;
    var recipesSkipped = 0;

    // Read the libraries once: adding while reading would let a recipe from
    // this bundle make the next one look like a duplicate of itself.
    final existingRecipes = {
      for (final r in _recipeRepository.getAllRecipesDBO()) r.id,
    };
    final existingMealNames = {
      for (final m in _customMealDataSource.getAllCustomMeals())
        _mealIdentity(m),
    };

    for (final meal in importedMeals) {
      if (existingMealNames.contains(_mealIdentity(meal))) {
        mealsSkipped++;
        continue;
      }
      // `saveCustomMeal` is still the writer: it owns the identity rule and
      // the box, and with the name absent it appends.
      await _customMealDataSource.saveCustomMeal(meal);
      existingMealNames.add(_mealIdentity(meal));
      mealsAdded++;
    }

    for (final recipe in importedRecipes) {
      if (existingRecipes.contains(recipe.id)) {
        recipesSkipped++;
        continue;
      }
      await _recipeRepository.saveRecipe(RecipeEntity.fromDBO(recipe));
      existingRecipes.add(recipe.id);
      recipesAdded++;
    }

    await _restorePhotos(archive);

    return LibraryImportResult(
      mealsAdded: mealsAdded,
      mealsSkipped: mealsSkipped,
      recipesAdded: recipesAdded,
      recipesSkipped: recipesSkipped,
    );
  }

  /// The same identity `CustomMealDataSource` dedupes by (barcode, or the name
  /// when there is none), lower-cased so that "Oatmeal" and "oatmeal" collide
  /// here as they do in the diary importers.
  static String _mealIdentity(MealDBO meal) =>
      (meal.code ?? meal.name ?? '').trim().toLowerCase();

  static ArchiveFile? _findFile(Archive archive, String name) {
    for (final f in archive.files) {
      if (f.isFile && f.name == name) return f;
    }
    return null;
  }

  static List<T> _decode<T>(
    ArchiveFile file,
    T Function(Map<String, dynamic>) fromJson,
    String label,
  ) {
    return ExportImportFailure.guardSync(
      ExportImportFailureReason.unreadableOrWrongFormat,
      'Could not parse $label',
      () {
        final text = utf8.decode(file.content as List<int>);
        final list = jsonDecode(text);
        if (list is! List) {
          throw FormatException('$label is not a JSON array');
        }
        return [
          for (final entry in list)
            fromJson(Map<String, dynamic>.from(entry as Map)),
        ];
      },
    );
  }

  /// Photos are restored for the whole bundle, not just the entries that were
  /// added: a skipped recipe may reference an image the recipient does not
  /// have, and the bytes are the one part that cannot be re-created.
  Future<void> _restorePhotos(Archive archive) async {
    final recipeDir = await UserImageStorage.ensureDirectory(
      UserImageKind.recipe,
    );
    final mealDir = await UserImageStorage.ensureDirectory(UserImageKind.meal);
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final sanitized = UserImageStorage.sanitizeRelative(entry.name);
      if (sanitized == null) continue;
      final parts = sanitized.split('/');
      final targetDir = parts[0] == UserImageKind.recipe.subdir
          ? recipeDir
          : mealDir;
      final dest = File('${targetDir.path}/${parts[1]}');
      // Never overwrite an image that is already there: a uuid names one
      // recipe, so a collision means the recipient already has this recipe and
      // its picture — writing over it would only risk a corrupt copy.
      if (await dest.exists()) continue;
      await dest.writeAsBytes(entry.content as List<int>, flush: true);
    }
  }
}
