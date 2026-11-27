import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/copy_or_delete_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The long-press dialog with the new third action, as a person sees it.
///
/// A widget test can say the save button exists and returns the right value.
/// It cannot say whether three actions fit one row on a phone, whether the
/// Russian "Сохранить в мои продукты" wraps into the Cancel button, or whether
/// the body text is long enough to push the actions off a short screen. That
/// needs a picture — and the previous feature in this area shipped a title
/// truncated to "…и рец…" that every passing test was happy with.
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

  for (final (locale, name) in [('ru', 'ru'), ('de', 'de')]) {
    testWidgets('the long-press dialog with a third action ($locale)', (
      tester,
    ) async {
      // A phone, at the tightest sensible height: the dialog has to fit with
      // three actions in a language that spells them out.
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
          locale: Locale(locale),
          home: const Scaffold(
            body: Center(child: CopyOrDeleteDialog(offersSaveToLibrary: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (update) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../goldens/overshoot/save-to-library-$name.png'),
        );
      }
    });
  }

  testWidgets('at 2x text, three actions still fit (de)', (tester) async {
    // German compounds are the widest of the shipped languages, and a large
    // system font is what turns "fits" into an overflow.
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
        locale: const Locale('de'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(
          body: Center(child: CopyOrDeleteDialog(offersSaveToLibrary: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (update) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/overshoot/save-to-library-de-2x.png'),
      );
    }
  });
}
