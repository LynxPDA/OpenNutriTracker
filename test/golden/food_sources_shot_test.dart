import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/bundled_food_override_data_source.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/food_sources_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../helpers/test_l10n.dart';

/// Settings → Food sources, as a person sees it.
///
/// Five rows, five switches, each with a subtitle. That is a lot of text to
/// fit on a phone, and Russian is the longest of the shipped locales — so the
/// picture has to be checked at the normal size and at double text.
void main() {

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

  setUp(() {
    locator.registerSingleton<GetConfigUsecase>(_FakeGetConfigUsecase());
    locator.registerSingleton<AddConfigUsecase>(_FakeAddConfigUsecase());
    locator.registerSingleton<BundledFoodDataSource>(_FakeBundledTable());
    locator.registerSingleton<BundledFoodOverrideDataSource>(
      _FakeOverrides(),
    );
  });

  tearDown(() async => locator.reset());

  Future<void> pump(WidgetTester tester, {double scale = 1}) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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
        locale: const Locale('ru'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const FoodSourcesScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('every source has a switch and a subtitle (ru)', (tester) async {
    await pump(tester);

    expect(tester.takeException(), isNull);
    // Open Food Facts is the fifth switch, and its subtitle names it — the
    // row used to say "Always enabled" and had no switch at all.
    expect(
      find.bySemanticsIdentifier('food-source-off'),
      findsOneWidget,
    );
    expect(find.text(l10nRu.foodSourceOffDescription), findsOneWidget);
    // Neither the row count nor a build month: the Base foods row is a plain
    // description, like every other source.
    expect(find.textContaining('6169'), findsNothing);
    expect(find.textContaining('2026-11'), findsNothing);
    expect(find.text(l10nRu.foodSourceBundledDescription), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/overshoot/food-sources-ru.png'),
    );
  });

  testWidgets('the list survives 2x text (ru)', (tester) async {
    await pump(tester, scale: 2);

    expect(
      tester.takeException(),
      isNull,
      reason: 'five subtitled rows at double size must not overflow',
    );

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/overshoot/food-sources-ru-2x.png'),
    );
  });
}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      ConfigEntity(true, true, false, AppThemeEntity.system);
}

class _FakeAddConfigUsecase extends Fake implements AddConfigUsecase {}

class _FakeBundledTable extends Fake implements BundledFoodDataSource {
  @override
  bool get isLoaded => true;

  @override
  int get rowCount => 6169;

  @override
  Future<void> load() async {}
}

class _FakeOverrides extends Fake implements BundledFoodOverrideDataSource {
  @override
  bool get isLoaded => true;

  @override
  int get count => 0;

  @override
  Future<void> load() async {}
}
