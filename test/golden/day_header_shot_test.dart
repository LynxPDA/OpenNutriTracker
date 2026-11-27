import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/usecase/get_profiles_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/day_info_widget.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The diary's day header, in the languages that write a date differently.
///
/// A date is the one string on that screen a translator cannot supply, so it
/// has to come from the formatter's own locale tables — and the picture is how
/// you see whether it did.
void main() {
  const update = bool.fromEnvironment('UPDATE_GOLDENS');

  setUpAll(() async {
    final loader = FontLoader('Nunito');
    loader.addFont(
      Future.value(
        ByteData.view(
          File(
            '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
          ).readAsBytesSync().buffer,
        ),
      ),
    );
    await loader.load();
  });

  setUp(() {
    locator.registerFactory<MealDetailBloc>(() => _NoopMealDetailBloc());
    locator.registerFactory<HomeBloc>(() => _NoopHomeBloc());
    locator.registerFactory<GetProfilesUsecase>(_NoProfilesUsecase.new);
  });

  tearDown(() async => locator.reset());

  Future<void> pump(
    WidgetTester tester, {
    required String locale,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<EnergyUnitProvider>(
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
          locale: Locale(locale),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DayInfoWidget(
                // A Thursday in June, so the weekday and month are both
                // visible in every locale.
                selectedDay: DateTime(2026, 6, 15),
                currentDay: DateTime(2026, 6, 16),
                trackedDayEntity: null,
                userActivities: const [],
                breakfastIntake: const [],
                lunchIntake: const [],
                dinnerIntake: const [],
                snackIntake: const [],
                usesImperialUnits: false,
                showActivityTracking: false,
                onDeleteIntake: (_, _) {},
                onDeleteActivity: (_, _) {},
                onCopyIntake: (_, _, _) {},
                onCopyActivity: (_, _) {},
                breakfastSharePct: 25,
                lunchSharePct: 25,
                dinnerSharePct: 25,
                snackSharePct: 25,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Russian and Chinese are the two that share almost no letters with the
  // English the bug produced, so they are the ones whose picture fails first.
  for (final locale in ['ru', 'zh']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('day header $locale at ${scale}x', (tester) async {
        await pump(tester, locale: locale, scale: scale);

        expect(tester.takeException(), isNull);

        if (update) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              '../goldens/overshoot/day-header-$locale-${scale}x.png',
            ),
          );
        }
      });
    }
  }
}

class _NoopMealDetailBloc extends Fake implements MealDetailBloc {}

class _NoopHomeBloc extends Fake implements HomeBloc {}

class _NoProfilesUsecase extends Fake implements GetProfilesUsecase {}
