import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/edit_intake_sheet.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// Changing the amount of a food that is already logged.
///
/// The old dialog asked for one number with no context: no food name, no
/// unit, no way to see what the number would do to the day. This drives the
/// replacement the way a person would — type a new amount and watch the
/// energy follow.
MealEntity _oats() => const MealEntity(
      code: 'oats',
      name: 'Oatmeal',
      url: null,
      mealQuantity: '100',
      mealUnit: 'g',
      servingQuantity: 40,
      servingUnit: 'g',
      servingSize: '1 serving',
      nutriments: MealNutrimentsEntity(
        energyKcal100: 370,
        proteins100: 13,
        fat100: 7,
        carbohydrates100: 60,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
      ),
      source: MealSourceEntity.custom,
    );

IntakeEntity _intake({double amount = 127}) => IntakeEntity(
      id: 'intake-1',
      unit: 'g',
      amount: amount,
      type: IntakeTypeEntity.breakfast,
      dateTime: DateTime(2026, 6, 15, 8),
      meal: _oats(),
    );

Widget _wrap({String locale = 'en'}) {
  return ChangeNotifierProvider<EnergyUnitProvider>(
    create: (_) => EnergyUnitProvider(),
    child: MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      home: const Scaffold(body: SizedBox.shrink()),
    ),
  );
}

/// Opens the sheet and leaves it on screen, returning what it will pop.
Future<Future<double?>> _open(WidgetTester tester, {String locale = 'en'}) async {
  late Future<double?> result;
  await tester.pumpWidget(_wrap(locale: locale));

  final context = tester.element(find.byType(Scaffold));
  result = showEditIntakeSheet(context, intake: _intake());
  await tester.pumpAndSettle();
  return result;
}

void main() {
  final l10nEn = lookupS(const Locale('en'));

  testWidgets('the sheet names the food it is editing', (tester) async {
    await _open(tester);

    // The old dialog said only "Изменить запись": two cards open at once and
    // there was no way to tell which one the number belonged to.
    expect(find.text('Oatmeal'), findsOneWidget);
  });

  testWidgets('a round amount reads as a round number', (tester) async {
    await _open(tester);

    // 127.00 was the old field's idea of 127.
    expect(find.text('127'), findsOneWidget);
    expect(find.text('127.00'), findsNothing);
  });

  testWidgets('the energy updates as the amount is typed', (tester) async {
    await _open(tester);

    // 370 kcal per 100 g: 127 g is 469.9, shown rounded to 470. The sheet
    // reads as a label, so a logged amount of 127 g must not print 469.9.
    expect(find.textContaining('470'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '200');
    await tester.pumpAndSettle();

    expect(find.textContaining('740'), findsOneWidget);
    expect(find.textContaining('470'), findsNothing);
  });

  testWidgets('the macros follow the amount too', (tester) async {
    await _open(tester);

    await tester.enterText(find.byType(TextFormField).first, '200');
    await tester.pumpAndSettle();

    // 13 g protein per 100 g becomes 26 g at 200 g.
    expect(find.textContaining('26'), findsOneWidget);
  });

  testWidgets('a serving is offered when the food has one', (tester) async {
    await _open(tester);

    // A 40 g serving is the unit people think in for porridge; the old
    // dialog could only take grams.
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();

    expect(find.text(l10nEn.servingLabel), findsWidgets);
  });

  testWidgets('cancelling returns nothing', (tester) async {
    final result = await _open(tester);

    await tester.tap(find.text(l10nEn.dialogCancelLabel));
    await tester.pumpAndSettle();

    expect(await result, isNull);
  });

  testWidgets('confirming returns the amount in grams', (tester) async {
    final result = await _open(tester);

    await tester.tap(find.bySemanticsIdentifier('edit-intake-save'));
    await tester.pumpAndSettle();

    expect(await result, 127);
  });

  testWidgets('a Russian sheet is Russian throughout', (tester) async {
    await _open(tester, locale: 'ru');

    final s = lookupS(const Locale('ru'));
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' ');

    expect(texts.contains(s.quantityLabel), isTrue);
    expect(texts.contains(s.gramUnit), isTrue);
  });
}
