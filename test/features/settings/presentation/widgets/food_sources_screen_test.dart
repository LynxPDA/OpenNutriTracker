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
/// The Base foods row is a plain description: neither a build month nor the
/// table's row count is something the user can act on in a list of sources.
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

  testWidgets('the saved-foods row is named after the shelf it fills', (
    tester,
  ) async {
    // The row used to borrow `saveIntakeToLibraryLabel`, which is the *action*
    // ("Save to my foods") — in a list of sources it read as a button. The
    // name and the action are separate strings now.
    await pump(tester);

    final row = find.bySemanticsIdentifier('food-source-own-products');
    expect(
      find.descendant(of: row, matching: find.text(l10nEn.foodSourceOwnProductsLabel)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.text(l10nEn.saveIntakeToLibraryLabel),
      ),
      findsNothing,
      reason: 'the action wording must not come back as a source name',
    );
  });

  testWidgets('switching Open Food Facts off is stored', (tester) async {
    await pump(tester);

    await tester.tap(
      find.bySemanticsIdentifier('food-source-off'),
    );
    await tester.pumpAndSettle();

    expect(addConfig.saved?[FoodSourceEntity.off.code], isFalse);
  });

  testWidgets('the Base foods row carries no count and no build version', (
    tester,
  ) async {
    await pump(tester);

    // The row used to append the table's row count. Neither that nor a build
    // month is something the user can act on in a list of sources, so the
    // row is a plain description now.
    expect(find.text(l10nEn.foodSourceBundledRowCount(42)), findsNothing);
    expect(find.textContaining('2026-11'), findsNothing);
    expect(find.text(l10nEn.foodSourceBundledDescription), findsOneWidget);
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
