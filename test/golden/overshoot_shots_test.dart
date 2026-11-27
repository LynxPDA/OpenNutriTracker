import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_progress_bar.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_ring.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';

/// Renders the two widgets at the sizes the app uses, so the change can be
/// looked at rather than only asserted.
///
/// Run with `--update-goldens` to write the PNGs into
/// `test/goldens/overshoot/`. Their absence is not a failure by itself:
/// without that flag a missing file fails, which is why the whole suite skips
/// these unless `UPDATE_GOLDENS` is set.
void main() {
  const update = bool.fromEnvironment('UPDATE_GOLDENS');

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The test font draws every glyph as a box, which would make the
    // screenshots useless for judging spacing and weight.
    final loader = FontLoader('Roboto');
    final file = File('/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf');
    if (file.existsSync()) {
      loader.addFont(
        Future.value(
          ByteData.view(file.readAsBytesSync().buffer),
        ),
      );
      await loader.load();
    }
  });

  Widget frame(Widget child) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(
          backgroundColor: AppPalette.light.surface,
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCardish(child: child),
              ],
            ),
          ),
        ),
      );

  testWidgets('bars: under, just over, strongly over', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      frame(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            _BarRow(label: 'under  30 / 60 g', value: 30, goal: 60, color: Color(0xFF4E9F3D)),
            SizedBox(height: 16),
            _BarRow(label: 'just over  61 / 56 g', value: 61, goal: 56, color: Color(0xFF4E9F3D)),
            SizedBox(height: 16),
            _BarRow(label: 'strong  109 / 65 g', value: 109, goal: 65, color: Color(0xFF4E9F3D)),
            SizedBox(height: 16),
            _BarRow(label: 'fraction  57 / 56 g', value: 57, goal: 56, color: Color(0xFF4E9F3D)),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (update) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/overshoot/bars.png'),
      );
    }
  });

  testWidgets('rings: 45 %, on target, 109 % and 170 %', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 260));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      frame(
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: const [
            _RingRow(percent: 0.45, label: '45 %'),
            _RingRow(percent: 1.0, label: '100 %'),
            _RingRow(percent: 1.09, label: '109 %'),
            _RingRow(percent: 1.7, label: '170 %'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (update) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/overshoot/rings.png'),
      );
    }
  });
}

/// The card the app puts these on, near enough for judging contrast.
class AppCardish extends StatelessWidget {
  final Widget child;
  const AppCardish({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppPalette.light.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.light.border),
        ),
        child: child,
      );
}

class _BarRow extends StatelessWidget {
  final String label;
  final double value;
  final double goal;
  final Color color;
  const _BarRow({
    required this.label,
    required this.value,
    required this.goal,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          GoalProgressBar(value: value, goal: goal, color: color),
        ],
      );
}

class _RingRow extends StatelessWidget {
  final double percent;
  final String label;
  const _RingRow({required this.percent, required this.label});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GoalRing(
            percent: percent,
            radius: 40,
            lineWidth: 10,
            color: const Color(0xFF4E9F3D),
            animation: false,
            center: Text(
              label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
}
