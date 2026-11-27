import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/log_tray.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/log_tray_quantity_sheet.dart';
import 'package:opennutritracker/generated/l10n.dart';

MealEntity _meal({
  String? name = 'Oats',
  double? servingQuantity,
  bool liquid = false,
}) {
  return MealEntity(
    code: 'oats',
    name: name,
    url: null,
    mealQuantity: '100',
    mealUnit: liquid ? 'ml' : 'g',
    servingQuantity: servingQuantity,
    servingUnit: liquid ? 'ml' : 'g',
    servingSize: null,
    source: MealSourceEntity.custom,
    nutriments: MealNutrimentsEntity(
      energyKcal100: 380,
      carbohydrates100: 60,
      fat100: 7,
      proteins100: 13,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    ),
  );
}

LogTrayItem _item({
  MealEntity? meal,
  String unit = 'g',
  double amount = 100,
  String amountLabel = '100 g',
}) => LogTrayItem(
  meal: meal ?? _meal(),
  unit: unit,
  amount: amount,
  amountLabel: amountLabel,
);

Widget _app(Widget child) => ChangeNotifierProvider<EnergyUnitProvider>(
  // The sheet reads the user's energy unit to label its preview; a sheet
  // opened without a provider cannot build at all.
  create: (_) => EnergyUnitProvider(),
  child: MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: child),
  ),
);

void main() {
  group('LogTray.replaceAt', () {
    test('swaps the entry in place instead of moving it to the end', () {
      final tray = LogTray()
        ..add(_item(amountLabel: 'first'))
        ..add(_item(amountLabel: 'second'))
        ..add(_item(amountLabel: 'third'));

      tray.replaceAt(1, _item(amountLabel: 'edited'));

      // The order is the order the foods were picked in, so an edit must not
      // read as a different kind of change.
      expect(tray.items.map((i) => i.amountLabel), [
        'first',
        'edited',
        'third',
      ]);
    });

    test('notifies listeners so the list redraws', () {
      final tray = LogTray()..add(_item());
      var notified = 0;
      tray.addListener(() => notified++);

      tray.replaceAt(0, _item(amountLabel: '200 g'));

      expect(notified, 1);
    });
  });

  group('quantity sheet', () {
    testWidgets('opens on the amount the row already holds', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showLogTrayQuantitySheet(context, _item(amount: 150)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('150'), findsOneWidget);
    });

    testWidgets('a typed amount and unit come back converted to grams', (
      tester,
    ) async {
      LogTrayQuantityEdit? result;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showLogTrayQuantitySheet(context, _item());
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '2');
      await tester.pumpAndSettle();

      // Pick the ounce unit: 2 oz is 56.7 g, which is what the row must
      // store — the label alone would be a lie the diary then repeats.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('oz').last);
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsIdentifier('log-tray-quantity-save'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.amount, closeTo(56.7, 0.1));
      expect(result!.amountLabel, contains('oz'));
    });

    testWidgets('an empty field cannot be saved, and closes nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showLogTrayQuantitySheet(context, _item(amount: 100)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '');
      await tester.pumpAndSettle();

      // Disabled rather than closing with no result: a sheet that vanishes on
      // an empty field reads as "saved nothing" and hides the mistake.
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('dismissing leaves the row alone', (tester) async {
      LogTrayQuantityEdit? result;
      var closed = false;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showLogTrayQuantitySheet(context, _item());
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, isNull);
    });
  });
}
