// The Add-food screen's toolbar: a meal-type title between two actions.
//
// On a 390 dp phone in Russian the title had room for about three letters and
// a half: "Завтрак" arrived as "Завт…", "Перекус" as "Пере…". "Быстрое
// добавление" is the widest action label in the app, and it sat next to an
// unlabelled ⊕ that gave no clue how it differed from it.
//
// The test drives the real screen, so the toolbar is laid out with the real
// actions at the real width. What it asserts is the property that broke — the
// title is readable, not clipped — rather than a particular pixel width.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/add_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/food_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../../helpers/fake_favourites.dart';

class _NoProducts implements ProductsRepository {
  @override
  Future<List<MealEntity>> getOFFProductsByString(String searchString) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoIntakes implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _Config implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      ConfigEntity(true, true, false, AppThemeEntity.system);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoCustomMeals implements CustomMealDataSource {
  @override
  List<MealDBO> getAllCustomMeals() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoRecipes implements RecipeDataSource {
  @override
  List<RecipeDBO> getAllRecipes() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _NoCache implements RemoteSearchCacheDataSource {
  @override
  Future<void> cacheFromSearch(Iterable<MealDBO> meals) async {}

  @override
  List<MealDBO> getAllByMostRecentlyTouched() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

final _getIt = GetIt.instance;
FakeFavourites? _favourites;

Future<void> _register() async {
  await _getIt.reset();
  final config = _Config();
  final useCase = SearchProductsUseCase(
    _NoProducts(),
    _NoIntakes(),
    _NoCustomMeals(),
    _NoCache(),
    _NoRecipes(),
    config,
  );
  _getIt.registerFactory<AddMealBloc>(() => AddMealBloc(config));
  _getIt.registerFactory<ProductsBloc>(() => ProductsBloc(useCase, config));
  _getIt.registerFactory<FoodBloc>(() => FoodBloc(useCase, config));
  _getIt.registerFactory<RecentMealBloc>(
    () => RecentMealBloc(_NoIntakes(), config),
  );
  await _favourites?.dispose();
  final favourites = _favourites = FakeFavourites();
  _getIt.registerFactory<FavouriteMealBloc>(
    () => FavouriteMealBloc(favourites.get, config),
  );
  _getIt.registerFactory<FavouriteToggleBloc>(
    () => FavouriteToggleBloc(favourites.get, favourites.toggle),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required String locale,
  required AddMealType type,
  double scale = 1,
}) async {
  // A 390 x 844 phone: the width the title ran out of room on.
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      key: ValueKey(type),
      theme: buildAppTheme(AppPalette.light),
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      locale: Locale(locale),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      // The screen reads its meal type and day off the route arguments, so
      // this route supplies them. The key is per-pump: a second pump in the
      // same test would otherwise reuse the first route's state, and
      // `didChangeDependencies` would keep the previous meal type.
      home: Builder(
        builder: (context) => Material(
          child: Navigator(
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: RouteSettings(
                arguments: AddMealScreenArguments(type, DateTime(2026, 11, 26)),
              ),
              builder: (context) => AddMealScreen(key: UniqueKey()),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The meal-type title in the toolbar, whatever widget carries it.
Finder _title(String expected) => find.textContaining(
  expected,
  findRichText: true,
);

void main() {
  setUp(() async => _register());
  tearDown(() async {
    await _favourites?.dispose();
    await _getIt.reset();
  });

  testWidgets('the meal-type title is not clipped in Russian at 1x', (
    tester,
  ) async {
    // "Быстрое добавление" is the longest action the toolbar carries.
    for (final (type, name) in const [
      (AddMealType.breakfastType, 'Завтрак'),
      (AddMealType.snackType, 'Перекус'),
    ]) {
      await _pump(tester, locale: 'ru', type: type);
      await tester.pumpAndSettle();

      expect(
        _title(name),
        findsOneWidget,
        reason: '«$name» must be readable, not «Завт…»',
      );
      final title = tester.widget<RichText>(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(RichText),
        ).first,
      );
      expect(
        title.text.toPlainText(),
        name,
        reason: 'the whole word, with no ellipsis baked into the text',
      );
    }
  });

  testWidgets('the title survives a doubled font in Russian', (tester) async {
    await _pump(tester, locale: 'ru', type: AddMealType.breakfastType, scale: 2);

    expect(
      tester.takeException(),
      isNull,
      reason: 'the toolbar sizes its actions to the room the title leaves',
    );
    expect(
      _title('Завтрак'),
      findsOneWidget,
      reason: 'at 2x the title shrinks rather than vanishing',
    );
  });
}
