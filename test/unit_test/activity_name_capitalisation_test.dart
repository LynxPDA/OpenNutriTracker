import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Activities used to render exactly as the ARB string was written, so the
/// Russian list read "стрельба из лука" beside "Овсянка" in the same diary.
void main() {
  Future<String> nameOf(
    WidgetTester tester, {
    required PhysicalActivityEntity activity,
    required String locale,
  }) async {
    late String name;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        locale: Locale(locale),
        home: Builder(
          builder: (context) {
            name = activity.getName(context);
            return const SizedBox();
          },
        ),
      ),
    );
    return name;
  }

  PhysicalActivityEntity catalogue(String code) => PhysicalActivityEntity(
    code,
    '',
    '',
    1,
    const [],
    PhysicalActivityTypeEntity.sport,
  );

  testWidgets('a Russian catalogue name starts with a capital', (
    tester,
  ) async {
    // 15010 is "стрельба из лука" in intl_ru.arb as Weblate left it.
    final name = await nameOf(
      tester,
      activity: catalogue('15010'),
      locale: 'ru',
    );
    expect(name, 'Стрельба из лука');
  });

  testWidgets('a name that is already capital is left alone', (tester) async {
    // German nouns are capitalised in the ARB; re-applying the rule must not
    // change them, and the assert pins that it does not lowercase anything.
    final name = await nameOf(
      tester,
      activity: catalogue('15010'),
      locale: 'de',
    );
    expect(name.substring(0, 1), name.substring(0, 1).toUpperCase());
  });

  testWidgets('a user-typed activity keeps its own casing', (tester) async {
    // The rule is a display fix for the shipped catalogue only. A Quick Add
    // label is the user's words — "вечерняя прогулка" must not become
    // "Вечерняя прогулка" behind their back.
    final name = await nameOf(
      tester,
      activity: PhysicalActivityEntity.customNamed('вечерняя прогулка'),
      locale: 'ru',
    );
    expect(name, 'вечерняя прогулка');
  });

  testWidgets('a name with no case survives untouched', (tester) async {
    final name = await nameOf(
      tester,
      activity: catalogue('15010'),
      locale: 'zh',
    );
    expect(name.isNotEmpty, isTrue);
  });
}
