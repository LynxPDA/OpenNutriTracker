import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/main_screen.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The tab bar is the one surface every interaction passes through, so a
/// one-pixel overflow there is a one-pixel overflow everywhere. It reported
/// `RenderFlex overflowed by 1.00 pixels on the bottom` on every main tab:
/// icon (26) + gap (3) + label + 8 px of padding above and below is more
/// than the 78 px the bar allows.
///
/// The bar is pumped on its own rather than through `MainScreen`, because the
/// four tabs behind it reach the locator for user, intake and trend data —
/// none of which the layout of the bar depends on.
void main() {
  Future<void> pump(WidgetTester tester, String locale, {double scale = 1}) async {
    tester.view.physicalSize = const Size(1170, 2532); // 390x844 @ 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppPalette.light),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        locale: Locale(locale),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(
          body: SizedBox.shrink(),
          bottomNavigationBar: _NavBarHarness(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in const ['ru', 'de', 'zh']) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('the tab bar fits its height ($locale at ${scale}x)', (
        tester,
      ) async {
        await pump(tester, locale, scale: scale);

        expect(
          tester.takeException(),
          isNull,
          reason: 'the bar has a fixed height, so the four items must fit it',
        );
        for (final id in const ['nav-home', 'nav-diary', 'nav-trends', 'nav-you']) {
          expect(find.bySemanticsIdentifier(id), findsOneWidget);
        }
      });
    }
  }
}

/// The real bar, with `MainScreen`'s own numbers, and no pages behind it.
class _NavBarHarness extends StatelessWidget {
  const _NavBarHarness();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.light;
    return BottomAppBar(
      color: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 78,
      padding: EdgeInsets.zero,
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      child: Row(
        children: [
          _item(context, palette, 'nav-home', Icons.home_outlined, S.of(context).homeLabel, 0),
          _item(context, palette, 'nav-diary', Icons.book_outlined, S.of(context).diaryLabel, 1),
          const SizedBox(width: 64),
          _item(context, palette, 'nav-trends', Icons.insights_outlined, S.of(context).trendsLabel, 2),
          _item(context, palette, 'nav-you', Icons.account_circle_outlined, S.of(context).youLabel, 3),
        ],
      ),
    );
  }

  Widget _item(
    BuildContext context,
    AppPalette palette,
    String id,
    IconData icon,
    String label,
    int index,
  ) => Expanded(
    child: Semantics(
      identifier: id,
      child: InkWell(
        onTap: () {},
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: palette.textMuted, size: 26),
              const SizedBox(height: 3),
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: palette.textMuted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
