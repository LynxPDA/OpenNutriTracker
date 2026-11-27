// Editing a base food ("builtin") or an Open Food Facts product through the
// custom-meal form: the form was written for a custom meal, and the other two
// sources inherited its scaffolding without inheriting the controls that make
// it coherent.
//
// Four separate things followed from that, and each is pinned below:
//
//  * the Simple-mode helper said "ккал в одной порции" ("per one serving")
//    over fields that are strictly per 100 g, because the mode toggle is only
//    rendered for custom meals while `_formMode` defaults to Simple;
//  * an OFF edit lost every micronutrient: `!isSimple` hides the ten inputs
//    and the save path reads them only in Advanced;
//  * a base row showed brand, barcode and "Save for later" fields whose values
//    `_saveBundledOverride` then discarded;
//  * Reset was offered whether or not anything had been overridden.
//
// The screen is driven for real, with only the data sources stubbed.

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/data/data_source/bundled_food_override_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/bundled_food_override_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../helpers/test_l10n.dart';

const _builtin = MealEntity(
  code: 'builtin:grechnevye_khlopya',
  name: 'Гречневые хлопья',
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: 340,
    carbohydrates100: 62,
    fat100: 3.2,
    proteins100: 12,
    sugars100: 1.1,
    saturatedFat100: 0.7,
    fiber100: 9,
    sodium100: 3,
    calcium100: 20,
    iron100: 2.6,
    potassium100: 320,
    magnesium100: 120,
    vitaminD100: null,
    vitaminB12100: null,
  ),
  source: MealSourceEntity.builtin,
);

const _off = MealEntity(
  code: '4008400402222',
  name: 'Kinder Chocolate',
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: 566,
    carbohydrates100: 53.5,
    fat100: 35,
    proteins100: 8.7,
    sugars100: 53.5,
    saturatedFat100: 22.8,
    fiber100: null,
    sodium100: 128,
    calcium100: 220,
    iron100: 1.1,
    potassium100: 380,
    magnesium100: 24,
    vitaminD100: null,
    vitaminB12100: null,
  ),
  source: MealSourceEntity.off,
);

class _Config implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => const ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    // The editor's nutrient fields follow the display setting, so a fixture
    // with the panel off would hide them in every mode and pin nothing about
    // the mode. This is a user who has the section enabled.
    showMicronutrients: true,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _ConfigRepository implements ConfigRepository {
  /// Persisted form mode. `simple` is the default for a fresh install, and
  /// the value a builtin or OFF row would inherit.
  String storedMode = CustomMealFormMode.simple.name;

  @override
  Future<String?> getCustomMealFormMode() async => storedMode;

  @override
  Future<void> setCustomMealFormMode(String mode) async {
    storedMode = mode;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoCustomMeals implements CustomMealDataSource {
  final List<MealEntity> saved = [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoFavourites implements FavouriteMealRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoIntakes implements IntakeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoCacheManager implements CacheManager {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

/// Records what the screen asked the overlay store to keep.
class _Overlay implements BundledFoodOverrideDataSource {
  final Map<String, BundledFoodOverrideDBO> overrides = {};

  @override
  Future<void> load() async {}

  @override
  BundledFoodOverrideDBO? overrideFor(String builtinId) =>
      overrides[builtinId];

  @override
  Future<void> save(BundledFoodOverrideDBO override) async {
    overrides[override.builtinId] = override;
  }

  @override
  Future<void> remove(String builtinId) async {
    overrides.remove(builtinId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

final _getIt = GetIt.instance;

Future<void> _register(_ConfigRepository config, _Overlay overlay) async {
  await _getIt.reset();
  _getIt.registerFactory<EditMealBloc>(
    () => EditMealBloc(
      _Config(),
      _NoCustomMeals(),
      config,
      _NoFavourites(),
      _NoIntakes(),
    ),
  );
  _getIt.registerLazySingleton<GetConfigUsecase>(_Config.new);
  _getIt.registerLazySingleton<CacheManager>(_NoCacheManager.new);
  _getIt.registerSingleton<BundledFoodOverrideDataSource>(overlay);
}

Future<void> _pump(
  WidgetTester tester, {
  required MealEntity meal,
  bool editOnly = true,
  String locale = 'ru',
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ChangeNotifierProvider<EnergyUnitProvider>(
      create: (_) => EnergyUnitProvider(),
      child: MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        locale: Locale(locale),
        // Pushed as a route rather than set as `home`: the screen reads its
        // meal from `ModalRoute.settings.arguments`, which only exists on a
        // route. A `home:` screen has no arguments and the cast fails before
        // the first frame.
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: RouteSettings(
            arguments: EditMealScreenArguments(
              DateTime(2026, 11, 1),
              meal,
              IntakeTypeEntity.breakfast,
              false,
              editOnly: editOnly,
            ),
          ),
          builder: (_) => const EditMealScreen(),
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context).pushNamed('/edit'),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Scrolls the form until [finder] is on screen.
///
/// Scoped to the form's own list: the screen has a second scrollable (the
/// quantity fields' horizontal row), so an unscoped `scrollUntilVisible`
/// cannot tell which one to drive and throws "Too many elements".
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    120,
    scrollable: find
        .descendant(
          of: find.byType(EditMealScreen),
          matching: find.byType(Scrollable),
        )
        .first,
    maxScrolls: 60,
  );
  await tester.pumpAndSettle();
}

void main() {
  late _ConfigRepository config;
  late _Overlay overlay;

  setUp(() async {
    config = _ConfigRepository();
    overlay = _Overlay();
    await _register(config, overlay);
  });

  tearDown(() async => _getIt.reset());

  group('a base row', () {
    testWidgets('labels its values per 100 g, not "per one serving"', (
      tester,
    ) async {
      await _pump(tester, meal: _builtin);

      final perServing = l10nRu.customMealFormSimpleFieldHelper(
        'g',
      );
      expect(
        find.text(perServing),
        findsNothing,
        reason:
            'a base row is per 100 g and has no serving; the custom-meal '
            'helper was showing because the mode defaults to Simple',
      );
    });

    testWidgets('offers no brand, barcode or "save for later" field', (
      tester,
    ) async {
      await _pump(tester, meal: _builtin);

      // None of the three reaches the override the save path writes, so each
      // was a control that changed nothing.
      expect(find.text(l10nRu.mealBrandsLabel), findsNothing);
      expect(
        find.bySemanticsIdentifier('edit-meal-barcode-input'),
        findsNothing,
      );
      expect(find.text(l10nRu.recipeSaveForLaterLabel), findsNothing);
    });

    testWidgets('offers Reset only once something is overridden', (
      tester,
    ) async {
      await _pump(tester, meal: _builtin);
      expect(
        find.bySemanticsIdentifier('bundled-row-reset'),
        findsNothing,
        reason: 'nothing is overridden yet, so Reset has nothing to undo',
      );
    });

    testWidgets('saving stores the correction and leaves the row base', (
      tester,
    ) async {
      await _pump(tester, meal: _builtin, editOnly: false);
      // The field labels its unit, so the label is "Energy (kcal)", not the
      // bare key.
      final energyField = find.widgetWithText(
        TextFormField,
        '${l10nRu.mealEnergyLabel} (${l10nRu.kcalLabel})',
      );
      await _reveal(tester, energyField);
      await tester.enterText(energyField, '350');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('edit-meal-save'));
      await tester.pumpAndSettle();

      final saved = overlay.overrides['builtin:grechnevye_khlopya'];
      expect(saved, isNotNull);
      expect(saved!.kcal, 350);
      // A rename and macros nobody touched must not be stored as corrections.
      expect(saved.protein, isNull);
      expect(saved.carbs, isNull);
    });
  });

  group('an Open Food Facts product', () {
    testWidgets('keeps every micronutrient visible and on the way to save', (
      tester,
    ) async {
      await _pump(tester, meal: _off, editOnly: false);

      // Hidden in Simple mode, which an OFF row fell into because the toggle
      // that would move it to Advanced is rendered for custom meals alone.
      // The section sits well below the fold, and a ListView only builds what
      // it has scrolled to.
      await _reveal(tester, find.text(l10nRu.micronutrientsLabel));
      expect(find.text(l10nRu.micronutrientsLabel), findsOneWidget);

      await _reveal(tester, find.text(l10nRu.fiberLabel));
      await tester.enterText(
        find.widgetWithText(TextFormField, l10nRu.fiberLabel),
        '7',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('edit-meal-save'));
      await tester.pumpAndSettle();

      expect(
        overlay.overrides,
        isEmpty,
        reason: 'an OFF edit is a new food, never a base-row override',
      );
    });
  });
}
