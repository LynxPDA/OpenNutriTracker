import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/macro_nutriments_widget.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/day_info_widget.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_favourites.dart';

/// A logged meal far past the day's macro targets.
///
/// `overshoot_shots_test` renders `GoalProgressBar` on its own, which shows
/// the widget works but not that a screen uses it. The Diary is the screen
/// that does, and it must draw the bars past 100 % rather than clamping them:
/// 20 g of carbohydrate and 200 g have to look different.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final file = File(
      '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    );
    if (!file.existsSync()) return;
    final bytes = ByteData.view(file.readAsBytesSync().buffer);
    // Both families: this test builds a bare `MaterialApp` (Roboto), while
    // the app's own theme asks for Nunito. Loading only one leaves half the
    // frame as tofu boxes.
    for (final family in ['Roboto', 'Nunito']) {
      final loader = FontLoader(family)..addFont(Future.value(bytes));
      await loader.load();
    }
    // Without the icon font every Material icon renders as an empty square,
    // which turns a layout regression into something this golden cannot see.
    final iconFile = File(
      '/home/lynx/fvm/versions/3.44.6/bin/cache/artifacts/material_fonts/'
      'MaterialIcons-Regular.otf',
    );
    if (iconFile.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(iconFile.readAsBytesSync().buffer)));
      await iconLoader.load();
    }
  });

  /// 300 g of a very fatty, very carby food: 180 g of fat and 60 g of
  /// carbohydrate against a tracked day that barely allows either.
  IntakeEntity heavyIntake() => IntakeEntity(
    id: 'intake-1',
    unit: 'g',
    amount: 300,
    type: IntakeTypeEntity.breakfast,
    dateTime: DateTime(2026, 11, 24, 8),
    meal: MealEntity(
      code: 'meal-1',
      name: 'Солёные крекеры',
      url: null,
      mealQuantity: '100',
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: '100 g',
      nutriments: MealNutrimentsEntity(
        energyKcal100: 450,
        carbohydrates100: 20,
        fat100: 60,
        proteins100: 5,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
      ),
      source: MealSourceEntity.custom,
    ),
  );

  Widget app() => ChangeNotifierProvider<EnergyUnitProvider>(
    // The intake rows label their energy in the user's unit.
    create: (_) => EnergyUnitProvider(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      locale: const Locale('ru'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: DayInfoWidget(
            selectedDay: DateTime(2026, 11, 24),
            currentDay: DateTime(2026, 11, 24),
            // A day with a real carb ceiling, so the macro bars have
            // something to be past: 300 g of crackers is 60 g of carbs
            // against 50, 180 g of fat against 70 and 15 g of protein
            // against 140.
            trackedDayEntity: TrackedDayEntity(
              day: DateTime(2026, 11, 24),
              calorieGoal: 2000,
              caloriesTracked: 1350,
              carbsGoal: 50,
              carbsTracked: 60,
              fatGoal: 70,
              fatTracked: 180,
              proteinGoal: 140,
              proteinTracked: 15,
            ),
            userActivities: const [],
            breakfastIntake: [heavyIntake()],
            lunchIntake: const [],
            dinnerIntake: const [],
            snackIntake: const [],
            usesImperialUnits: false,
            onDeleteIntake: (_, _) {},
            onDeleteActivity: (_, _) {},
            onCopyIntake: (_, _, _) {},
            onCopyActivity: (_, _) {},
          ),
        ),
      ),
    ),
  );

  setUp(() {
    locator
      ..registerFactory<MealDetailBloc>(_NoopMealDetailBloc.new)
      ..registerLazySingleton<HomeBloc>(_NoopHomeBloc.new)
      ..registerLazySingleton<DiaryBloc>(_NoopDiaryBloc.new)
      ..registerFactory<FavouriteToggleBloc>(
        () =>
            FavouriteToggleBloc(FakeFavourites().get, FakeFavourites().toggle),
      );
  });

  tearDown(() async => locator.reset());

  testWidgets('the diary draws the macro bars past their targets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // The bars sit under the day's header, which the 300 g of crackers push
    // far enough down that a screenshot of the top would not contain them.
    await tester.ensureVisible(find.byType(MacroNutrientsView));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/overshoot/diary-overshoot-ru.png'),
    );
  });
}

class _NoopMealDetailBloc extends Fake implements MealDetailBloc {}

class _NoopHomeBloc extends Fake implements HomeBloc {}

class _NoopDiaryBloc extends Fake implements DiaryBloc {}
