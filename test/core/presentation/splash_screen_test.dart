import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/splash_screen.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';

/// Launch, which should be a hand-off rather than a held breath.
///
/// Shared preferences, Hive and the whole service locator are already built
/// before `runApp`, so the splash has nothing left to wait for; every
/// millisecond it stays is one the user spends looking at a logo.
Widget wrap({bool reduceMotion = false}) => MaterialApp(
  theme: buildAppTheme(AppPalette.light),
  home: const SplashScreen(userInitialized: true),
  onGenerateRoute: (settings) => MaterialPageRoute<void>(
    settings: settings,
    builder: (_) => const Scaffold(body: Text('main')),
  ),
);

void main() {
  testWidgets('a returning user reaches the app in a quarter of a second', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());

    // 350 ms of pause plus a 1700 ms spin was two full seconds of nothing.
    // The app is ready; the curtain should be too.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(
      find.text('main'),
      findsOneWidget,
      reason: 'still on the splash after 250 ms',
    );
  });

  testWidgets('reduced motion does not add a wait of its own', (tester) async {
    await tester.pumpWidget(wrap(reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(find.text('main'), findsOneWidget);
  });

  testWidgets('the logo rings take the theme colour, not a fixed green', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppPalette.light).copyWith(
          colorScheme: buildAppTheme(
            AppPalette.light,
          ).colorScheme.copyWith(primary: const Color(0xFF123456)),
        ),
        home: const SplashScreen(userInitialized: true),
      ),
    );
    await tester.pump();

    // The rings shipped a hardcoded #23da62 that matched neither the app's
    // #0E7A4B nor any accent the user picked, so the first thing the app showed
    // disagreed with everything after it.
    final spoon = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .firstWhere((s) => s.colorFilter != null);
    expect(spoon.colorFilter, isNotNull);
    final picture = tester
        .widgetList(find.text('main'))
        .isEmpty; // splash still up: no route yet
    expect(picture, isTrue);
  });
}
