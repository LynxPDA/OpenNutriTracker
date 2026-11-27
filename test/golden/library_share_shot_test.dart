import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/custom_meals_bloc.dart';
import 'package:opennutritracker/features/settings/domain/usecase/download_sample_csv_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/download_sample_json_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_meals_csv_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_meals_json_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_recipes_csv_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_recipes_json_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/library_share_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The share dialog as a person sees it: title, what the file does and does
/// not contain, and the two actions.
///
/// A widget test can assert the buttons exist and which events they emit. It
/// cannot say whether the Russian title wraps to a third line, whether the
/// subtitle reads as a warning or as boilerplate, or whether the two actions
/// fit one dialog row on a phone. That needs a picture.
class _SeededBloc extends ExportImportBloc {
  _SeededBloc(ExportImportState seeded)
    : super(
        _Unused(),
        _Unused(),
        _UnusedMealsCsv(),
        _UnusedRecipesCsv(),
        _Unused(),
        _Unused(),
        _UnusedMealsJson(),
        _UnusedRecipesJson(),
        // The dialog only reads the pre-seeded state below, so no use case
        // runs. `implements` rather than a cast: a `Fake` cannot be cast to a
        // concrete class, and every call here would throw if it could.
        _Unused(),
      ) {
    emit(seeded);
  }

  @override
  void add(ExportImportEvent event) {}
}

/// Stands in for every collaborator of the bloc. Nothing here is reached:
/// the state is seeded and `add` is a no-op.
///
/// One class per import use case rather than one implementing all four:
/// `importFromPickedFile` returns a different result type in each, so a
/// single class cannot satisfy them at once.
class _Unused extends Fake
    implements
        ExportDataUsecase,
        ImportDataUsecase,
        DownloadSampleCsvUsecase,
        DownloadSampleJsonUsecase,
        SettingsBloc {}

class _UnusedMealsCsv extends Fake implements ImportMealsCsvUsecase {}

class _UnusedRecipesCsv extends Fake implements ImportRecipesCsvUsecase {}

class _UnusedMealsJson extends Fake implements ImportMealsJsonUsecase {}

class _UnusedRecipesJson extends Fake implements ImportRecipesJsonUsecase {}

void main() {
  const update = bool.fromEnvironment('UPDATE_GOLDENS');

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Roboto');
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

  tearDown(() async => locator.reset());

  for (final (locale, name) in [('ru', 'ru'), ('de', 'de')]) {
    testWidgets('the share dialog ($locale)', (tester) async {
      tester.view.physicalSize = const Size(1080, 1500);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      locator.registerSingleton<ExportImportBloc>(
        _SeededBloc(ExportImportInitial()),
      );

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: Locale(locale),
          home: const Scaffold(body: Center(child: LibraryShareDialog())),
        ),
      );
      await tester.pump();

      if (update) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../goldens/overshoot/library-share-$name.png'),
        );
      }
    });

    testWidgets('the share dialog after receiving a library ($locale)', (
      tester,
    ) async {
      // The result state is the one that says what happened, and it is the
      // string most likely to overflow: four numbers in one sentence.
      tester.view.physicalSize = const Size(1080, 1500);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      locator.registerSingleton<ExportImportBloc>(
        _SeededBloc(
          const LibraryImportResultState(
            mealsAdded: 12,
            mealsSkipped: 3,
            recipesAdded: 4,
            recipesSkipped: 1,
          ),
        ),
      );
      // Registered so the dialog can resolve them; never built, never
      // dispatched to, so `Fake`'s `noSuchMethod` carries each one.
      locator.registerSingleton<CustomMealsBloc>(_UnusedCustomMealsBloc());
      locator.registerSingleton<RecipesBloc>(_UnusedRecipesBloc());
      locator.registerSingleton<HomeBloc>(_UnusedHomeBloc());
      locator.registerSingleton<DiaryBloc>(_UnusedDiaryBloc());
      locator.registerSingleton<CalendarDayBloc>(_UnusedCalendarDayBloc());

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: Locale(locale),
          home: const Scaffold(body: Center(child: LibraryShareDialog())),
        ),
      );
      await tester.pump();

      if (update) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../goldens/overshoot/library-received-$name.png'),
        );
      }
    });
  }
}

// A finished import refreshes these five, so each needs an `add` that does
// nothing rather than `Fake`'s throwing `noSuchMethod`.
class _UnusedCustomMealsBloc extends Fake implements CustomMealsBloc {
  @override
  void add(CustomMealsEvent event) {}
}

class _UnusedRecipesBloc extends Fake implements RecipesBloc {
  @override
  void add(RecipesEvent event) {}
}

class _UnusedHomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

class _UnusedDiaryBloc extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) {}
}

class _UnusedCalendarDayBloc extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) {}
}
