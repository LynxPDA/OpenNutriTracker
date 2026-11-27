import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_library_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_library_usecase.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

/// Handing your own products and recipes to another person.
///
/// Three properties carry the feature, and each has a test below: the bundle
/// is small enough to send (it must not carry the diary), the receiving side
/// gains libraries rather than diary entries, and nothing the recipient
/// already had under the same name is overwritten.
late Directory _photosDir;

void main() {
  late Box<MealDBO> senderMeals;
  late Box<RecipeDBO> senderRecipes;
  late Box<MealDBO> receiverMeals;
  late Box<RecipeDBO> receiverRecipes;

  setUpAll(() {
    // Importing a library restores the photos it carries, and that goes
    // through `path_provider`, which needs a binding before it can be asked
    // where the documents directory is.
    TestWidgetsFlutterBinding.ensureInitialized();
    // The plugin has no implementation in a test, so point the documents
    // directory at a temporary folder the restore can actually write to.
    _photosDir = Directory.systemTemp.createTempSync('library_photos');
    PathProviderPlatform.instance = _FakePathProvider(_photosDir.path);
    registerHiveAdaptersOnce();
  });

  tearDownAll(() {
    if (_photosDir.existsSync()) _photosDir.deleteSync(recursive: true);
  });

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('library_exchange');
    Hive.init(dir.path);
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    var seq = 0;
    Future<Box<T>> open<T>() async {
      final box = await Hive.openBox<T>('lib_${T}_${seq++}');
      return box;
    }

    senderMeals = await open<MealDBO>();
    senderRecipes = await open<RecipeDBO>();
    receiverMeals = await open<MealDBO>();
    receiverRecipes = await open<RecipeDBO>();
  });

  MealNutrimentsDBO nutriments(double kcal) => MealNutrimentsDBO(
    energyKcal100: kcal,
    carbohydrates100: 1,
    fat100: 1,
    proteins100: 1,
    sugars100: 0,
    saturatedFat100: 0,
    fiber100: 0,
  );

  MealDBO meal(String name, {String? code, double kcal = 100}) => MealDBO(
    code: code,
    name: name,
    brands: '',
    thumbnailImageUrl: null,
    mainImageUrl: null,
    url: null,
    mealQuantity: '100',
    mealUnit: 'g',
    servingQuantity: 100,
    servingUnit: 'g',
    servingSize: '',
    nutriments: nutriments(kcal),
    source: MealSourceDBO.custom,
  );

  RecipeDBO recipe(String id, String name) => RecipeDBO(
    id: id,
    name: name,
    description: null,
    ingredients: const [],
    totalWeightG: 0,
    aggregatedNutrimentsPer100: nutriments(100),
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    servingsCount: null,
    tags: null,
    imagePath: null,
  );

  ExportLibraryUsecase senderExporter() => ExportLibraryUsecase(
    RecipeRepository(RecipeDataSource(_provider(senderMeals, senderRecipes))),
    CustomMealDataSource(_provider(senderMeals, senderRecipes)),
  );

  ImportLibraryUsecase receiverImporter() => ImportLibraryUsecase(
    RecipeRepository(
      RecipeDataSource(_provider(receiverMeals, receiverRecipes)),
    ),
    CustomMealDataSource(_provider(receiverMeals, receiverRecipes)),
  );

  test('the shared bundle carries the two libraries and nothing else', () async {
    // The whole reason for a separate export: sending a friend your recipes
    // must not also send your diary. Any other file in the zip is a leak.
    await senderMeals.add(meal('My porridge'));
    await senderRecipes.add(recipe('r1', 'My borscht'));

    final archive = await senderExporter().assembleArchive();

    expect(
      archive.files.map((f) => f.name).toSet(),
      {'custom_meals.json', 'user_recipes.json'},
    );
  });

  test('the receiver gains the libraries', () async {
    await senderMeals.add(meal('My porridge'));
    await senderRecipes.add(recipe('r1', 'My borscht'));
    final bytes = ZipEncoder().encode(
      await senderExporter().assembleArchive(),
    );

    final result = await receiverImporter().importFromZipBytes(bytes);

    expect(result.mealsAdded, 1);
    expect(result.recipesAdded, 1);
    expect(receiverMeals.values.single.name, 'My porridge');
    expect(receiverRecipes.values.single.name, 'My borscht');
  });

  test('a product the receiver already has is skipped, not overwritten', () async {
    // Two people both have an "Овсянка", with different recipes and different
    // calories. The library's own save path overwrites by name, which is
    // right for re-importing your own backup and wrong here: it would change
    // the recipient's numbers without saying so.
    await senderMeals.add(meal('Овсянка', kcal: 350));
    await receiverMeals.add(meal('Овсянка', kcal: 120));
    final bytes = ZipEncoder().encode(
      await senderExporter().assembleArchive(),
    );

    final result = await receiverImporter().importFromZipBytes(bytes);

    expect(result.mealsAdded, 0);
    expect(result.mealsSkipped, 1);
    expect(
      receiverMeals.values.single.nutriments.energyKcal100,
      120,
      reason: "the recipient's own food keeps its own numbers",
    );
  });

  test('the name match ignores case, as the library itself does', () async {
    await senderMeals.add(meal('Oatmeal'));
    await receiverMeals.add(meal('oatmeal', kcal: 99));
    final bytes = ZipEncoder().encode(
      await senderExporter().assembleArchive(),
    );

    final result = await receiverImporter().importFromZipBytes(bytes);

    expect(result.mealsSkipped, 1);
    expect(receiverMeals.values.single.name, 'oatmeal');
  });

  test('a barcode is the identity when there is one', () async {
    // Two products can borrow each other's names and still be different
    // foods; a barcode settles it. Same code means the same product.
    await senderMeals.add(meal('Renamed bar', code: '12345678'));
    await receiverMeals.add(meal('Original bar', code: '12345678'));
    final bytes = ZipEncoder().encode(
      await senderExporter().assembleArchive(),
    );

    final result = await receiverImporter().importFromZipBytes(bytes);

    expect(result.mealsSkipped, 1);
    expect(receiverMeals.values.single.name, 'Original bar');
  });

  test('a recipe arrives once even if the same file is opened twice', () async {
    await senderRecipes.add(recipe('r1', 'Borscht'));
    final bytes = ZipEncoder().encode(
      await senderExporter().assembleArchive(),
    );
    final importer = receiverImporter();

    final first = await importer.importFromZipBytes(bytes);
    final second = await importer.importFromZipBytes(bytes);

    expect(first.recipesAdded, 1);
    expect(second.recipesAdded, 0);
    expect(second.recipesSkipped, 1);
    expect(
      receiverRecipes.values,
      hasLength(1),
      reason: 'recipes dedupe on the uuid the bundle preserves',
    );
  });

  test('a bundle with neither file is refused rather than half-applied', () async {
    final wrong = Archive()
      ..addFile(ArchiveFile('user_intake.json', 2, utf8.encode('[]')));

    await expectLater(
      receiverImporter().importFromZipBytes(ZipEncoder().encode(wrong)),
      throwsA(isA<Exception>()),
    );
    expect(receiverMeals.values, isEmpty);
  });

  test('a full backup can also be opened as a library', () async {
    // The file names are shared on purpose, so someone sent a whole backup
    // instead of a library bundle still receives the products and recipes —
    // and, because only these two files are read, still no diary.
    final full = Archive()
      ..addFile(
        ArchiveFile(
          'custom_meals.json',
          0,
          utf8.encode(jsonEncode([meal('Shared').toJson()])),
        ),
      )
      ..addFile(ArchiveFile('user_intake.json', 2, utf8.encode('[]')));

    final result = await receiverImporter().importFromZipBytes(
      ZipEncoder().encode(full),
    );

    expect(result.mealsAdded, 1);
    expect(receiverMeals.values.single.name, 'Shared');
  });
}

/// The two use cases reach only the recipe and custom-meal boxes; every other
/// box is left unset so that touching one fails loudly.
FakeHiveDBProvider _provider(
  Box<MealDBO> mealBox,
  Box<RecipeDBO> recipeBox,
) => FakeHiveDBProvider(customMealBox: mealBox, recipeBox: recipeBox);


/// The documents directory, which is where a restored photo is written.
class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}
