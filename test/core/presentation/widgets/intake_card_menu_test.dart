import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The `⋮` on a logged entry.
///
/// It used to hold one item — "share" — while the actions a person actually
/// wants (change the amount, move it, remove it) were hidden behind a long
/// press that behaved differently on each screen. A menu that does not list
/// what the row can do teaches the wrong thing about the row.
IntakeEntity intake() => IntakeEntity(
  id: 'intake-1',
  unit: 'g',
  amount: 150,
  type: IntakeTypeEntity.breakfast,
  dateTime: DateTime(2026, 1, 1),
  meal: const MealEntity(
    code: 'meal',
    name: 'Oatmeal',
    url: null,
    mealQuantity: '100',
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: 'g',
    servingSize: '100 g',
    nutriments: MealNutrimentsEntity(
      energyKcal100: 200,
      carbohydrates100: 20,
      fat100: 10,
      proteins100: 5,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    ),
    source: MealSourceEntity.custom,
  ),
);

/// What the card reported, so a test can tell "the menu offered it" from
/// "the menu did nothing when picked".
class _Calls {
  bool edited = false;
  bool viewed = false;
  bool deleted = false;
  bool moved = false;
  bool savedToLibrary = false;
  bool shared = false;
}

Widget _wrap(
  _Calls calls, {
  bool canSaveToLibrary = false,
  bool canEdit = true,
  bool canMove = true,
  Locale locale = const Locale('en'),
}) => ChangeNotifierProvider<EnergyUnitProvider>(
  create: (_) => EnergyUnitProvider(),
  child: MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      S.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: IntakeCard(
        key: const ValueKey('card'),
        intake: intake(),
        firstListElement: false,
        usesImperialUnits: false,
        onShare: () => calls.shared = true,
        onEditAmount: canEdit ? (_) => calls.edited = true : null,
        onViewFood: canEdit ? (_) => calls.viewed = true : null,
        onMoveIntake: canMove ? (_) => calls.moved = true : null,
        onDelete: (_) => calls.deleted = true,
        onSaveToLibrary: canSaveToLibrary
            ? (_) => calls.savedToLibrary = true
            : null,
      ),
    ),
  ),
);

Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.bySemanticsIdentifier('intake-item-menu'));
  await tester.pumpAndSettle();
}

void main() {
  final s = lookupS(const Locale('en'));

  testWidgets('the menu names the things the row can do', (tester) async {
    await tester.pumpWidget(_wrap(_Calls()));
    await openMenu(tester);

    // Every one of these was reachable only by long-pressing, and where the
    // long press led depended on which screen you were on.
    expect(find.text(s.shareFoodLabel), findsOneWidget);
    expect(find.text(s.deleteLabel), findsOneWidget);
    expect(find.text(s.editAmountLabel), findsOneWidget);
    expect(find.text(s.viewFoodLabel), findsOneWidget);
    expect(find.text(s.copyToAnotherMealLabel), findsOneWidget);
  });

  testWidgets('picking an action reports it and closes the menu', (
    tester,
  ) async {
    final calls = _Calls();
    await tester.pumpWidget(_wrap(calls));
    await openMenu(tester);

    await tester.tap(find.text(s.editAmountLabel));
    await tester.pumpAndSettle();

    expect(calls.edited, isTrue);
    expect(find.text(s.editAmountLabel), findsNothing, reason: 'menu closed');
  });

  testWidgets('a row that cannot delete does not offer it', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<EnergyUnitProvider>(
        create: (_) => EnergyUnitProvider(),
        child: MaterialApp(
          localizationsDelegates: const [
            S.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: IntakeCard(
              key: const ValueKey('card'),
              intake: intake(),
              firstListElement: false,
              usesImperialUnits: false,
            ),
          ),
        ),
      ),
    );
    // A card rendered without callbacks — a drag feedback, a preview — gets
    // no menu at all rather than a menu of dead items. There is no button to
    // open, so opening it is not part of this test.
    expect(find.bySemanticsIdentifier('intake-item-menu'), findsNothing);
    expect(find.text(s.deleteLabel), findsNothing);
    expect(find.text(s.shareFoodLabel), findsNothing);
  });

  testWidgets('saving to the library appears only when it can act', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_Calls(), canSaveToLibrary: true));
    await openMenu(tester);

    expect(find.text(s.saveIntakeToLibraryLabel), findsOneWidget);
  });

  testWidgets('and is absent when the library already holds the food', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_Calls()));
    await openMenu(tester);

    expect(find.text(s.saveIntakeToLibraryLabel), findsNothing);
  });

  testWidgets('a Russian menu is Russian', (tester) async {
    await tester.pumpWidget(
      _wrap(_Calls(), locale: const Locale('ru')),
    );
    await openMenu(tester);

    final ru = lookupS(const Locale('ru'));
    expect(find.text(ru.editAmountLabel), findsOneWidget);
    expect(find.text(ru.editAmountLabel), isNot(lookupS(const Locale('en')).editAmountLabel));
  });
}
