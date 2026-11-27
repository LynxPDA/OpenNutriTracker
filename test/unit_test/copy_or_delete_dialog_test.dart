import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/copy_or_delete_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// The long-press dialog offers "save to my products" only when it can act.
///
/// Two things are pinned here. The third action appears only for an entry the
/// library does not hold — an action that names a food already saved is a
/// dead button. And the dialog returns a [CopyOrDeleteChoice], not a `bool`:
/// when it returned `bool`, the activity caller compared it to `true`/`false`,
/// which a `bool?` and an enum comparison silently turned into "nothing
/// happens", and the compiler did not complain.
void main() {
  Widget host(Widget child) => MaterialApp(
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: Builder(builder: (context) => child)),
  );

  Future<CopyOrDeleteChoice?> show(
    WidgetTester tester, {
    required bool offersSaveToLibrary,
  }) async {
    CopyOrDeleteChoice? result;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<CopyOrDeleteChoice>(
                context: context,
                builder: (context) => CopyOrDeleteDialog(
                  offersSaveToLibrary: offersSaveToLibrary,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('three actions when the food can be saved', (tester) async {
    await show(tester, offersSaveToLibrary: true);

    expect(find.bySemanticsIdentifier('diary-save-to-library'), findsOneWidget);
  });

  testWidgets('no save action when the library already holds the food',
      (tester) async {
    await show(tester, offersSaveToLibrary: false);

    expect(find.bySemanticsIdentifier('diary-save-to-library'), findsNothing);
  });

  testWidgets('the save action reports saveToLibrary, not a bool',
      (tester) async {
    await tester.runAsync(() async {});
    CopyOrDeleteChoice? chosen;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await showDialog<CopyOrDeleteChoice>(
                context: context,
                builder: (context) =>
                    const CopyOrDeleteDialog(offersSaveToLibrary: true),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('diary-save-to-library'));
    await tester.pumpAndSettle();

    expect(chosen, CopyOrDeleteChoice.saveToLibrary);
  });

  testWidgets('delete still reports delete', (tester) async {
    CopyOrDeleteChoice? chosen;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await showDialog<CopyOrDeleteChoice>(
                context: context,
                builder: (context) => const CopyOrDeleteDialog(),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();

    expect(chosen, CopyOrDeleteChoice.delete);
  });
}
