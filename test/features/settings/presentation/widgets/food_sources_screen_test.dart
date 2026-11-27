import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/bundled_food_override_data_source.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/food_source_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/food_sources_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../../../helpers/test_l10n.dart';

/// Settings → Food sources lists every tier the search can draw from, and
/// each row is a switch. Open Food Facts used to sit below the list as a
/// permanently-enabled row; it is now the fifth switchable source.
///
/// The Base foods row carries a count and nothing else — a build month in the
/// subtitle told the user nothing they could act on.
void main() {
  late _FakeGetConfigUsecase getConfig;
  late _FakeAddConfigUsecase addConfig;

  setUp(() {
    getConfig = _FakeGetConfigUsecase();
    addConfig = _FakeAddConfigUsecase();
    locator.registerSingleton<GetConfigUsecase>(getConfig);
    locator.registerSingleton<AddConfigUsecase>(addConfig);
    locator.registerSingleton<BundledFoodDataSource>(_FakeBundledTable());
    locator.registerSingleton<BundledFoodOverrideDataSource>(
      _FakeOverrides(),
    );
  });

  tearDown(() async => locator.reset());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: const FoodSourcesScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('every source is a switch, Open Food Facts included', (
    tester,
  ) async {
    await pump(tester);

    for (final source in FoodSourceEntity.all) {
      final row = find.bySemanticsIdentifier(
        'food-source-${source.code.replaceAll('_', '-')}',
      );
      expect(row, findsOneWidget, reason: '${source.code} has no row');
      final tile = tester.widget<SwitchListTile>(
        find.descendant(of: row, matching: find.byType(SwitchListTile)),
      );
      expect(
        tile.onChanged,
        isNotNull,
        reason: '${source.code} is a switch that changes nothing',
      );
      expect(tile.value, isTrue, reason: '${source.code} must start on');
    }
  });

  testWidgets('switching Open Food Facts off is stored', (tester) async {
    await pump(tester);

    await tester.tap(
      find.bySemanticsIdentifier('food-source-off'),
    );
    await tester.pumpAndSettle();

    expect(addConfig.saved?[FoodSourceEntity.off.code], isFalse);
  });

  testWidgets('the Base foods row shows a count and no build version', (
    tester,
  ) async {
    await pump(tester);

    // The facts line is the count of rows the table actually holds: a
    // description of what the table is, or a build month, told the user
    // nothing they could act on.
    expect(find.text(l10nEn.foodSourceBundledRowCount(42)), findsOneWidget);
    expect(
      find.textContaining('2026-11'),
      findsNothing,
      reason: 'the table version is not something the user can act on',
    );
  });
}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity.empty();
}

class _FakeAddConfigUsecase extends Fake implements AddConfigUsecase {
  Map<String, bool>? saved;

  @override
  Future<void> setConfigFoodSourceToggles(Map<String, bool> toggles) async {
    saved = toggles;
  }
}

class _FakeBundledTable extends Fake implements BundledFoodDataSource {
  @override
  bool get isLoaded => true;

  @override
  int get rowCount => 42;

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
