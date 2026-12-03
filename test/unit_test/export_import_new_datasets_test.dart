import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/favourite_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/water_intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/weight_log_data_source.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_dbo.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/water_intake_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/fasting/data/data_source/fasting_data_source.dart';
import 'package:opennutritracker/features/fasting/data/repository/fasting_repository.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/test_l10n.dart';
import '../helpers/hive_test_setup.dart';

/// Covers the three datasets the bundle used to drop on the floor: the
/// user's own products, the water log and the fasting history. None of them
/// can be rebuilt from a food database, so a restore that lost them lost
/// data the user had no way to get back.
void main() {
  late Directory tempRoot;
  late PathProviderPlatform originalPathProvider;

  late Directory hiveHome;

  setUpAll(() async {
    // Not Hive.init('.'): the boxes are named per tag, so a run left its rows
    // in the repository and the next one opened them again — one device row
    // became five. A temporary home per run also means `git status` stays
    // clean.
    hiveHome = await Directory.systemTemp.createTemp('new_datasets_hive');
    Hive.init(hiveHome.path);
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('water_fasting_round');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    await tempRoot.delete(recursive: true);
  });

  test('a JSON export carries custom meals, water and fasting, and the '
      'import puts them back', () async {
    final source = await _openAll('src');

    await source.customMealBox.add(_meal('Porridge'));
    await source.waterBox.add(
      WaterIntakeDBO(
        id: 'sip-1',
        dateTime: DateTime(2026, 3, 1, 9),
        amountMl: 250,
      ),
    );
    await source.fastingBox.add(
      FastingSessionDBO(
        id: 'fast-1',
        startedAt: DateTime(2026, 3, 1, 20),
        targetDurationMinutes: 960,
        completedAt: DateTime(2026, 3, 2, 12),
      ),
    );

    final archive = await _exporterFor(source.provider).assembleArchive(
      format: ExportFormat.json,
      userActivityJsonFileName: ExportImportBloc.userActivityJsonFileName,
      userIntakeJsonFileName: ExportImportBloc.userIntakeJsonFileName,
      trackedDayJsonFileName: ExportImportBloc.trackedDayJsonFileName,
      recipeJsonFileName: ExportImportBloc.recipeJsonFileName,
      weightLogJsonFileName: ExportImportBloc.weightLogJsonFileName,
      customActivityTemplateJsonFileName:
          ExportImportBloc.customActivityTemplateJsonFileName,
    );

    for (final name in [
      ExportImportBloc.customMealJsonFileName,
      ExportImportBloc.waterIntakeJsonFileName,
      ExportImportBloc.fastingSessionJsonFileName,
    ]) {
      expect(archive.findFile(name), isNotNull, reason: '$name is exported');
    }

    final zip = File('${tempRoot.path}/backup.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive));

    final target = await _openAll('dst');
    final importer = _importerFor(target.provider, 'backup.zip', zip.uri);

    expect(
      await importer.importData(
        ExportImportBloc.userActivityJsonFileName,
        ExportImportBloc.userIntakeJsonFileName,
        ExportImportBloc.trackedDayJsonFileName,
        ExportImportBloc.recipeJsonFileName,
        ExportImportBloc.weightLogJsonFileName,
        ExportImportBloc.customActivityTemplateJsonFileName,
      ),
      isTrue,
    );

    expect(
      target.customMealBox.values.map((m) => m.name),
      contains('Porridge'),
      reason: 'the user-typed product survives the restore',
    );
    expect(target.waterBox.values.single.amountMl, 250);
    expect(target.fastingBox.values.single.id, 'fast-1');
  });

  test('a zip from before these files existed still imports', () async {
    // Written the way an older build wrote it: no custom_meals.json, no
    // water_intake.json, no fasting_sessions.json.
    final archive = Archive()
      ..addFile(_json(ExportImportBloc.userActivityJsonFileName, []))
      ..addFile(_json(ExportImportBloc.userIntakeJsonFileName, []))
      ..addFile(_json(ExportImportBloc.trackedDayJsonFileName, []));

    final zip = File('${tempRoot.path}/legacy.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive));

    final target = await _openAll('legacy_dst');
    await target.waterBox.add(
      WaterIntakeDBO(
        id: 'on-device',
        dateTime: DateTime(2026, 3, 1, 9),
        amountMl: 100,
      ),
    );

    final importer = _importerFor(target.provider, 'legacy.zip', zip.uri);

    expect(
      await importer.importData(
        ExportImportBloc.userActivityJsonFileName,
        ExportImportBloc.userIntakeJsonFileName,
        ExportImportBloc.trackedDayJsonFileName,
        ExportImportBloc.recipeJsonFileName,
        ExportImportBloc.weightLogJsonFileName,
        ExportImportBloc.customActivityTemplateJsonFileName,
      ),
      isTrue,
      reason: 'an archive without the new files is not a broken archive',
    );

    expect(
      target.waterBox.values.map((w) => w.id),
      ['on-device'],
      reason: 'a missing water file leaves the device log alone',
    );
  });

  test('a CSV export carries none of the three, and the warning says so', () async {
    // CSV has no shape for a custom meal's nested nutriments and no column
    // convention for a water log, so these three are JSON-only. That is a
    // deliberate limit, not an oversight — but it is only honest if the
    // dialog says it, because a user who picks CSV for a backup has no
    // other way to learn what they just left behind.
    final source = await _openAll('csv_src');
    await source.customMealBox.add(_meal('Porridge'));

    final archive = await _exporterFor(source.provider).assembleArchive(
      format: ExportFormat.csv,
      userActivityJsonFileName: ExportImportBloc.userActivityJsonFileName,
      userIntakeJsonFileName: ExportImportBloc.userIntakeJsonFileName,
      trackedDayJsonFileName: ExportImportBloc.trackedDayJsonFileName,
      recipeJsonFileName: ExportImportBloc.recipeJsonFileName,
      weightLogJsonFileName: ExportImportBloc.weightLogJsonFileName,
      customActivityTemplateJsonFileName:
          ExportImportBloc.customActivityTemplateJsonFileName,
    );

    for (final name in [
      ExportImportBloc.customMealJsonFileName,
      ExportImportBloc.waterIntakeJsonFileName,
      ExportImportBloc.fastingSessionJsonFileName,
    ]) {
      expect(archive.findFile(name), isNull, reason: '$name is JSON-only');
    }

    // The note is what tells the user; without these four words it named
    // recipes and photos and silently omitted the rest.
    final note = l10nEn.exportImportCsvRecipesNote;
    expect(note, contains('products'));
    expect(note, contains('water'));
    expect(note, contains('fasting'));
  });
}

ExportDataUsecase _exporterFor(FakeHiveDBProvider provider) => ExportDataUsecase(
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
);

ImportDataUsecase _importerFor(
  FakeHiveDBProvider provider,
  String fileName,
  Uri uri,
) => ImportDataUsecase(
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
  waterIntakeRepository: WaterIntakeRepository(WaterIntakeDataSource(provider)),
  fastingRepository: FastingRepository(FastingDataSource(provider)),
  pickFile: () async => _PickedFile(fileName, uri),
);

class _AllBoxes {
  _AllBoxes(
    this.provider, {
    required this.customMealBox,
    required this.waterBox,
    required this.fastingBox,
  });

  final FakeHiveDBProvider provider;
  final Box<MealDBO> customMealBox;
  final Box<WaterIntakeDBO> waterBox;
  final Box<FastingSessionDBO> fastingBox;
}

Future<_AllBoxes> _openAll(String tag) async {
  Future<Box<T>> open<T>(String name) =>
      Hive.openBox<T>('new_datasets_${tag}_$name');

  final customMealBox = await open<MealDBO>('custom_meal');
  final waterBox = await open<WaterIntakeDBO>('water');
  final fastingBox = await open<FastingSessionDBO>('fasting');

  // The bundle also carries the diary, activities and the recipe library,
  // so the provider has to back every box the use cases write through.
  return _AllBoxes(
    FakeHiveDBProvider(
      customMealBox: customMealBox,
      waterIntakeBox: waterBox,
      fastingBox: fastingBox,
      userActivityBox: await open<UserActivityDBO>('activity'),
      intakeBox: await open<IntakeDBO>('intake'),
      trackedDayBox: await open<TrackedDayDBO>('tracked_day'),
      recipeBox: await open<RecipeDBO>('recipe'),
      weightLogBox: await open<WeightLogDBO>('weight_log'),
      customActivityTemplateBox:
          await open<CustomActivityTemplateDBO>('template'),
      configBox: await open<ConfigDBO>('config'),
      favouriteMealBox: await open<FavouriteMealDBO>('favourite'),
    ),
    customMealBox: customMealBox,
    waterBox: waterBox,
    fastingBox: fastingBox,
  );
}

ArchiveFile _json(String name, Object content) {
  final bytes = utf8.encode(jsonEncode(content));
  return ArchiveFile(name, bytes.length, bytes);
}

MealDBO _meal(String name) => MealDBO(
  code: null,
  name: name,
  brands: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: 100,
  servingUnit: 'g',
  servingSize: '100 g',
  nutriments: MealNutrimentsDBO(
    energyKcal100: 100,
    carbohydrates100: 10,
    fat100: 2,
    proteins100: 5,
    sugars100: 1,
    saturatedFat100: 0.5,
    fiber100: 1,
  ),
  source: MealSourceDBO.custom,
);

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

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
  Future<int> length() => File(path!).length();

  @override
  Future<Uint8List> readAsBytes() => File(path!).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(path!).openRead().cast();
}
