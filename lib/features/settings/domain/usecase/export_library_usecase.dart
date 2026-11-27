import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/utils/export_write_verifier.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart'
    show ExportDataUsecase;

/// Writes the user's own library — hand-typed products and recipes — to a zip
/// small enough to send to another person.
///
/// The full backup in `ExportDataUsecase` already carries both, but it carries
/// everything else too: years of diary entries, weight, water, fasting, the
/// goal settings. Sending that to a friend to share a recipe is not sharing a
/// recipe, it is handing over a diary. This builds the same two files and the
/// photos they reference, and nothing else.
///
/// The archive is deliberately a valid bundle in the full importer's terms —
/// `custom_meals.json`, `user_recipes.json` and `recipe_images/` — so a
/// recipient can open it from either import path, and it can be read by a
/// future version of this app without a second format to keep working.
class ExportLibraryUsecase {
  final RecipeRepository _recipeRepository;
  final CustomMealDataSource _customMealDataSource;

  ExportLibraryUsecase(this._recipeRepository, this._customMealDataSource);

  /// Nothing here reaches the diary, so no tracked-day lock is needed: the
  /// two libraries are append-only from this use case's point of view.
  Future<bool> exportLibrary(String zipFileName) async {
    final archive = await assembleArchive();

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes.isEmpty) {
      throw StateError('Library archive was empty, refusing to save it');
    }

    return ExportImportFailure.guard(
      ExportImportFailureReason.writeFailed,
      'Could not save $zipFileName',
      () async {
        final result = await FilePicker.saveFile(
          fileName: zipFileName,
          type: FileType.custom,
          allowedExtensions: ['zip'],
          bytes: Uint8List.fromList(zipBytes),
        );
        if (result == null) return false; // user cancelled
        ExportWriteVerifier.verify(result, zipBytes.length);
        return true;
      },
    );
  }

  /// Builds the bundle in memory without touching the file picker, so a test
  /// can assert what a recipient would actually receive.
  Future<Archive> assembleArchive({
    String recipeJsonFileName = 'user_recipes.json',
    String customMealJsonFileName = 'custom_meals.json',
  }) async {
    final archive = Archive();

    final recipes = _recipeRepository.getAllRecipesDBO();
    final customMeals = _customMealDataSource.getAllCustomMeals();

    final recipeBytes = utf8.encode(
      jsonEncode(recipes.map((r) => r.toJson()).toList()),
    );
    archive.addFile(
      ArchiveFile(recipeJsonFileName, recipeBytes.length, recipeBytes),
    );

    final mealBytes = utf8.encode(
      jsonEncode(customMeals.map((m) => m.toJson()).toList()),
    );
    archive.addFile(
      ArchiveFile(customMealJsonFileName, mealBytes.length, mealBytes),
    );

    // Only the photos these two datasets point at. The full backup also
    // gathers from intakes and favourites; neither exists in a library
    // bundle, and pulling a diary photo in here would leak the very history
    // this format exists to leave out.
    for (final path in ExportDataUsecase.userImagePaths(
      recipes: recipes,
      customMeals: customMeals,
      intakes: const [],
    )) {
      await _addImage(archive, path);
    }

    return archive;
  }

  Future<void> _addImage(Archive archive, String sanitized) async {
    final file = File(await UserImageStorage.absolutePath(sanitized));
    if (!await file.exists()) return;
    final bytes = await file.readAsBytes();
    archive.addFile(ArchiveFile(sanitized, bytes.length, bytes));
  }
}
