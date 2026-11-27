import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:mockito/mockito.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/presentation/main_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/utils/demo/demo_seeder.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locale_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/theme_mode_provider.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_writer.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/main.dart';
import 'package:provider/provider.dart';

class _MockCacheManager extends Mock implements CacheManager {}

Future<void> _loadFonts() async {
  Future<void> loadFont(String family, List<String> paths) async {
    for (final p in paths) {
      final f = File(p);
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        final loader = FontLoader(family)
          ..addFont(Future.value(ByteData.view(bytes.buffer)));
        await loader.load();
        return;
      }
    }
  }

  await loadFont('Nunito', ['fonts/Nunito.ttf']);
  await loadFont('CustomIcons', ['fonts/CustomIcons.ttf']);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '/home/lynx/fvm/versions/3.44.6';
  await loadFont('MaterialIcons', [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
}

Widget _wrapApp({
  required bool userInitialized,
  required AppThemeEntity theme,
}) {
  return MultiProvider(
    key: UniqueKey(),
    providers: [
      ChangeNotifierProvider(
        create: (_) => ThemeModeProvider(appTheme: theme),
      ),
      ChangeNotifierProvider(
        create: (_) => LocaleProvider(
          locale: const Locale('ru'),
          onChanged: (_) {},
          calorieWidgetStore: locator<CalorieWidgetStore>(),
          relabelCalorieWidget: false,
        ),
      ),
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
      ),
    ],
    child: OpenNutriTrackerApp(userInitialized: userInitialized),
  );
}

void main() {
  late Directory tempDir;
  final outDir = Directory('/tmp/ont_audit3');
  final secureStore = <String, String>{
    'HiveEncryptionKeyTag': base64UrlEncode(Hive.generateSecureKey()),
  };

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
    outDir.createSync(recursive: true);
    tempDir = Directory.systemTemp.createTempSync('ont_ui_audit3_');

    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => tempDir.path);

    const secChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secChannel, (call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
      final key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          return key == null ? null : secureStore[key];
        case 'write':
          if (key != null && args['value'] is String) {
            secureStore[key] = args['value'] as String;
          }
          return null;
        case 'delete':
          if (key != null) secureStore.remove(key);
          return null;
        case 'containsKey':
          return key != null && secureStore.containsKey(key);
        case 'readAll':
          return Map<String, String>.from(secureStore);
        case 'deleteAll':
          secureStore.clear();
          return null;
      }
      return null;
    });

    await initLocator();
    await locator.unregister<CacheManager>();
    locator.registerSingleton<CacheManager>(_MockCacheManager());
    await seedDemoData(DemoSeedOptions.onboarding);
    final cfg = locator<HiveDBProvider>().configBox.get('ConfigKey');
    if (cfg != null) {
      cfg.hasAcceptedSendAnonymousData = true;
      await cfg.save();
    }
  });

  tearDownAll(() async {
    await locator.reset();
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<void> snap(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(OpenNutriTrackerApp),
      matchesGoldenFile('${outDir.path}/$name.png'),
    );
  }

  /// Pumps past the splash's spin, which is the only thing between
  /// `pumpWidget` and the route the audit drives. It used to be 2.05 s and
  /// the audit waited it out with a bare `pump(seconds: 3)`; the spin is now
  /// 180 ms, so this is the same wait expressed against the screen instead of
  /// a guess at how long it lasts.
  Future<void> passSplash(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
  }

  Future<void> settleAsync(WidgetTester tester, [int steps = 10]) async {
    for (int i = 0; i < steps; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('capture remaining flows + dark + onboarding', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final hasUser = await locator<UserDataSource>().hasUserData();

    // 1. Dark mode Home
    await tester.pumpWidget(
      _wrapApp(userInitialized: hasUser, theme: AppThemeEntity.dark),
    );
    await tester.pump(const Duration(seconds: 3));
    await settleAsync(tester, 12);
    final okBtn = find.byType(FilledButton);
    if (okBtn.evaluate().isNotEmpty) {
      await tester.tap(okBtn.first);
      await settleAsync(tester, 6);
    }
    await snap(tester, '21_home_dark_top_ru');
    final homeScroll = find.byType(CustomScrollView);
    if (homeScroll.evaluate().isNotEmpty) {
      await tester.drag(homeScroll.first, const Offset(0, -600));
      await settleAsync(tester, 8);
      for (final e in find.byType(IntakeCard).evaluate()) {
        final w = e.widget as IntakeCard;
        final texts = find.descendant(
          of: find.byWidget(w),
          matching: find.byType(Text),
        );
        for (final te in texts.evaluate()) {
          final tw = te.widget as Text;
          final rb = te.renderObject as RenderBox;
          // ignore: avoid_print
          print(
            'POS [${w.intake.meal.name}]: "${tw.data}" pos=${rb.localToGlobal(Offset.zero)} size=${rb.size}',
          );
        }
      }
      await snap(tester, '22_home_dark_meals_ru');
    }
    // 3. Light mode AddMeal -> Describe, LogTray, EditMealScreen
    await tester.pumpWidget(
      _wrapApp(userInitialized: hasUser, theme: AppThemeEntity.light),
    );
    await passSplash(tester);
    await tester.pump(const Duration(seconds: 3));
    await settleAsync(tester, 10);

    final navCtx = tester.element(find.byType(MainScreen));
    Navigator.of(navCtx).pushNamed(
      NavigationOptions.addMealRoute,
      arguments:
          AddMealScreenArguments(AddMealType.breakfastType, DateTime.now()),
    );
    await settleAsync(tester, 12);

    final describe = find.text('Описать');
    if (describe.evaluate().isNotEmpty) {
      await tester.tap(describe.first);
      await settleAsync(tester, 8);
      await snap(tester, '23_describe_meal_panel_ru');
      await tester.tap(describe.first);
      await settleAsync(tester, 6);
    }

    final searchField = find.byType(TextField);
    if (searchField.evaluate().isNotEmpty) {
      await tester.enterText(searchField.first, 'греч');
      await settleAsync(tester, 6);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settleAsync(tester, 20);

      final cards = find.byType(MealItemCard);
      if (cards.evaluate().length >= 2) {
        final add0 = find.descendant(
          of: cards.at(0),
          matching: find.byIcon(Icons.add_rounded),
        );
        final add1 = find.descendant(
          of: cards.at(1),
          matching: find.byIcon(Icons.add_rounded),
        );
        await tester.tap(add0.first);
        await settleAsync(tester, 6);
        await tester.tap(add1.first);
        await settleAsync(tester, 8);
        await snap(tester, '24_log_tray_collapsed_ru');

        final trayChip = find.byIcon(Icons.playlist_add_check_rounded);
        if (trayChip.evaluate().isNotEmpty) {
          await tester.tap(trayChip.first);
          await settleAsync(tester, 8);
          await snap(tester, '25_log_tray_expanded_ru');
        }
      }

      if (cards.evaluate().isNotEmpty) {
        final firstMeal = tester.widget<MealItemCard>(cards.first).mealEntity;
        Navigator.of(navCtx).pushNamed(
          NavigationOptions.editMealRoute,
          arguments: EditMealScreenArguments(
            DateTime.now(),
            firstMeal,
            AddMealType.breakfastType.getIntakeType(),
            false,
          ),
        );
        await settleAsync(tester, 10);
        await snap(tester, '26_edit_bundled_meal_top_ru');
        final editScroll = find.byType(SingleChildScrollView);
        if (editScroll.evaluate().isNotEmpty) {
          await tester.drag(editScroll.last, const Offset(0, -500));
          await settleAsync(tester, 6);
          await snap(tester, '27_edit_bundled_meal_bottom_ru');
        }
      }
    }

    Navigator.of(navCtx).pushNamed(
      NavigationOptions.editMealRoute,
      arguments: EditMealScreenArguments(
        DateTime.now(),
        MealEntity.empty(),
        AddMealType.breakfastType.getIntakeType(),
        false,
      ),
    );
    await settleAsync(tester, 10);
    await snap(tester, '28_create_custom_meal_ru');

    // 3. Onboarding intro
    await tester.pumpWidget(
      _wrapApp(userInitialized: false, theme: AppThemeEntity.light),
    );
    await tester.pump(const Duration(seconds: 3));
    await settleAsync(tester, 10);
    await snap(tester, '20_onboarding_intro_ru');
  });
}
