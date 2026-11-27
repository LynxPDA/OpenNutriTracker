import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/bundled_food_override_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/bundled_food_override_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/water_intake_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/fasting/data/repository/fasting_repository.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_data_source.dart';
import 'package:opennutritracker/features/fasting/data/data_source/fasting_data_source.dart';
import 'package:opennutritracker/core/data/data_source/favourite_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/water_intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/weight_log_data_source.dart';

/// A correction to a shipped row survives a backup and comes back unchanged.
///
/// It is user data: someone spent an evening fixing figures the table got
/// wrong, and a restore that silently drops them is the same failure as
/// losing a diary entry.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Box<BundledFoodOverrideDBO> overrideBox;
  late BundledFoodOverrideDataSource overrideStore;

  setUpAll(() async {
    tempRoot = await Directory.systemTemp.createTemp('override_export_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    Hive.init(tempRoot.path);
    // Every adapter, not just ours: the exporter reads the config, intake and
    // recipe boxes too, and a missing adapter fails at the first write.
    registerHiveAdaptersOnce();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
  });

  setUp(() async {
    overrideBox = await Hive.openBox<BundledFoodOverrideDBO>('export_override');
    await overrideBox.clear();
    overrideStore = BundledFoodOverrideDataSource(
      FakeHiveDBProvider(bundledFoodOverrideBox: overrideBox),
    );
    await overrideStore.load();
  });

  tearDown(() async {
    await overrideBox.close();
  });

  test('a correction and its photo survive export and import', () async {
    await overrideStore.save(
      BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        names: const {'ru': 'Гречка зелёная'},
        kcal: 310,
        localImagePath: 'meal_images/builtin_buckwheat.webp',
        updatedAt: DateTime.utc(2026, 11, 1, 9),
      ),
    );

    final archive = await _export(overrideStore);

    final file = archive.findFile('bundled_food_overrides.json');
    expect(file, isNotNull, reason: 'the corrections belong in the bundle');
    final decoded = jsonDecode(
      utf8.decode(file!.content as List<int>),
    ) as List;
    expect(decoded, hasLength(1));
    expect(decoded.single['builtinId'], 'builtin:buckwheat');
    expect(decoded.single['kcal'], 310);
    expect(
      decoded.single['localImagePath'],
      'meal_images/builtin_buckwheat.webp',
    );

    // A fresh device: nothing corrected yet.
    await overrideBox.clear();
    overrideStore.invalidate();

    await _import(archive, overrideStore);

    final restored = overrideStore.overrideFor('builtin:buckwheat')!;
    expect(restored.kcal, 310);
    expect(restored.names, {'ru': 'Гречка зелёная'});
    expect(restored.localImagePath, 'meal_images/builtin_buckwheat.webp');
  });

  test('importing the same bundle twice changes nothing', () async {
    await overrideStore.save(
      BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        kcal: 310,
        updatedAt: DateTime.utc(2026, 11, 1, 9),
      ),
    );
    final archive = await _export(overrideStore);

    await overrideBox.clear();
    overrideStore.invalidate();
    await _import(archive, overrideStore);
    final first = overrideStore.overrideFor('builtin:buckwheat')!;

    await _import(archive, overrideStore);
    final second = overrideStore.overrideFor('builtin:buckwheat')!;

    expect(second.kcal, first.kcal);
    expect(second.updatedAt, first.updatedAt);
    expect(overrideStore.count, 1, reason: 'no duplicate row appears');
  });

  test('import keeps the recipient\'s own photo', () async {
    // The recipient has corrected the same row and attached their own
    // picture. The sender's numbers should win — they were imported on
    // purpose — but not the sender's photo, which is not theirs to replace.
    await overrideStore.save(
      BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        localImagePath: 'meal_images/mine.webp',
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    final archive = await _export(overrideStore);

    await overrideBox.put(
      'builtin:buckwheat',
      BundledFoodOverrideDBO(
        builtinId: 'builtin:buckwheat',
        kcal: 999,
        localImagePath: 'meal_images/theirs.webp',
        updatedAt: DateTime.utc(2026, 5, 5),
      ),
    );
    overrideStore.invalidate();
    await overrideStore.load();

    await _import(archive, overrideStore);

    final merged = overrideStore.overrideFor('builtin:buckwheat')!;
    expect(merged.kcal, isNull, reason: 'the imported numbers won');
    expect(
      merged.localImagePath,
      'meal_images/theirs.webp',
      reason: 'the recipient keeps the photo already on their device',
    );
  });

  test('a bundle with no corrections imports cleanly', () async {
    // Every zip written before this feature is one of these.
    final archive = await _export(null);
    expect(archive.findFile('bundled_food_overrides.json'), isNotNull);
    final decoded = jsonDecode(
      utf8.decode(
        archive.findFile('bundled_food_overrides.json')!.content as List<int>,
      ),
    ) as List;
    expect(decoded, isEmpty);

    await _import(archive, overrideStore);
    expect(overrideStore.count, 0);
  });
}

Future<Archive> _export(BundledFoodOverrideDataSource? store) async {
  final provider = FakeHiveDBProvider(
    configBox: await _box<ConfigDBO>('config'),
    userActivityBox: await _box<UserActivityDBO>('activity'),
    intakeBox: await _box<IntakeDBO>('intake'),
    trackedDayBox: await _box<TrackedDayDBO>('tracked_day'),
    recipeBox: await _box<RecipeDBO>('recipe'),
    weightLogBox: await _box<WeightLogDBO>('weight_log'),
    customActivityTemplateBox: await _box<CustomActivityTemplateDBO>('tpl'),
    customMealBox: await _box<MealDBO>('custom_meal'),
    favouriteMealBox: await _box<FavouriteMealDBO>('fav'),
    waterIntakeBox: await _box<WaterIntakeDBO>('water'),
    fastingBox: await _box<FastingSessionDBO>('fasting'),
  );
  final exporter = ExportDataUsecase(
    UserActivityRepository(UserActivityDataSource(provider)),
    IntakeRepository(IntakeDataSource(provider)),
    TrackedDayRepository(TrackedDayDataSource(provider)),
    RecipeRepository(RecipeDataSource(provider)),
    CustomMealDataSource(provider),
    WeightLogRepository(WeightLogDataSource(provider)),
    CustomActivityTemplateRepository(
      CustomActivityTemplateDataSource(provider),
    ),
    ConfigRepository(ConfigDataSource(provider)),
    FavouriteMealRepository(
      FavouriteMealDataSource(provider),
      CustomMealDataSource(provider),
      RecipeDataSource(provider),
    ),
    waterIntakeRepository: WaterIntakeRepository(
      WaterIntakeDataSource(provider),
    ),
    fastingRepository: FastingRepository(FastingDataSource(provider)),
    bundledOverrideDataSource: store,
  );
  return exporter.assembleArchive(
    format: ExportFormat.json,
    userActivityJsonFileName: 'user_activity.json',
    userIntakeJsonFileName: 'user_intake.json',
    trackedDayJsonFileName: 'user_tracked_day.json',
    recipeJsonFileName: 'user_recipe.json',
    weightLogJsonFileName: 'weight_log.json',
    customActivityTemplateJsonFileName: 'custom_activity_templates.json',
  );
}

Future<Box<T>> _box<T>(String name) async {
  final box = await Hive.openBox<T>(name);
  await box.clear();
  return box;
}

Future<void> _import(
  Archive archive,
  BundledFoodOverrideDataSource store,
) async {
  final dir = await Directory.systemTemp.createTemp('override_zip_');
  final zipPath = '${dir.path}/bundle.zip';
  await File(zipPath).writeAsBytes(ZipEncoder().encode(archive));
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  final provider = FakeHiveDBProvider(
    configBox: await _box<ConfigDBO>('config'),
    userActivityBox: await _box<UserActivityDBO>('activity'),
    intakeBox: await _box<IntakeDBO>('intake'),
    trackedDayBox: await _box<TrackedDayDBO>('tracked_day'),
    recipeBox: await _box<RecipeDBO>('recipe'),
    weightLogBox: await _box<WeightLogDBO>('weight_log'),
    customActivityTemplateBox: await _box<CustomActivityTemplateDBO>('tpl'),
    customMealBox: await _box<MealDBO>('custom_meal'),
    favouriteMealBox: await _box<FavouriteMealDBO>('fav'),
    waterIntakeBox: await _box<WaterIntakeDBO>('water'),
    fastingBox: await _box<FastingSessionDBO>('fasting'),
  );

  final importer = ImportDataUsecase(
    UserActivityRepository(UserActivityDataSource(provider)),
    IntakeRepository(IntakeDataSource(provider)),
    TrackedDayRepository(TrackedDayDataSource(provider)),
    RecipeRepository(RecipeDataSource(provider)),
    WeightLogRepository(WeightLogDataSource(provider)),
    CustomActivityTemplateRepository(
      CustomActivityTemplateDataSource(provider),
    ),
    ConfigRepository(ConfigDataSource(provider)),
    FavouriteMealRepository(
      FavouriteMealDataSource(provider),
      CustomMealDataSource(provider),
      RecipeDataSource(provider),
    ),
    customMealDataSource: CustomMealDataSource(provider),
    waterIntakeRepository: WaterIntakeRepository(
      WaterIntakeDataSource(provider),
    ),
    fastingRepository: FastingRepository(FastingDataSource(provider)),
    bundledOverrideDataSource: store,
    pickFile: () async => _PickedFile('bundle.zip', Uri.file(zipPath)),
  );

  await importer.importData(
    'user_activity.json',
    'user_intake.json',
    'user_tracked_day.json',
    'user_recipe.json',
    'weight_log.json',
    'custom_activity_templates.json',
  );
}

/// `PlatformFile` is a `base` class, so it can only be extended, not
/// implemented — and the picker returns it, so the fake has to be one.
final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, this.uri);

  @override
  final String name;

  @override
  final Uri uri;

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => null;

  @override
  Future<int> length() => File(uri.toFilePath()).length();

  @override
  Future<Uint8List> readAsBytes() =>
      File(uri.toFilePath()).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() =>
      File(uri.toFilePath()).openRead().cast();
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getTemporaryPath() async => root;
}
