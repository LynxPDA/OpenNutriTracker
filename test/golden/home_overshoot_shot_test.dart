import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/kcal_goal_breakdown_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_breakdown_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_progress_bar.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_ring.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/widgets/dashboard_widget.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../fixture/user_entity_fixtures.dart';

/// The dashboard with the macros over their goals.
///
/// The widgets are covered in isolation by `overshoot_shots_test`, which
/// proves `GoalProgressBar` and `GoalRing` can draw an overshoot — not that
/// Home asks them to. Before this screen drew them, its bars and its ring
/// clamped to 100 % and looked identical whether the user was 5 g over or
/// twice the goal.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Roboto');
    final file = File(
      '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    );
    if (file.existsSync()) {
      loader.addFont(
        Future.value(ByteData.view(file.readAsBytesSync().buffer)),
      );
      await loader.load();
    }
  });

  setUp(() {
    locator.registerSingleton<GetKcalGoalBreakdownUsecase>(
      _FakeBreakdownUsecase(
        KcalGoalBreakdownEntity.compute(
          user: UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight,
          totalKcalActivities: 0,
        ),
      ),
    );
  });

  tearDown(() async => locator.reset());

  Widget app() => ChangeNotifierProvider(
    create: (_) => EnergyUnitProvider(usesKilojoules: false),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      locale: const Locale('ru'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: DashboardWidget(
            totalKcalSupplied: 2800,
            totalKcalBurned: 200,
            totalKcalDaily: 2500,
            // Over the goal: the ring is past 1.0 and has a tail to draw.
            totalKcalLeft: -300,
            // Carbs way over, fat just over, protein comfortably under, so
            // one frame shows all three cases at once.
            totalCarbsIntake: 250,
            totalFatsIntake: 78,
            totalProteinsIntake: 40,
            totalCarbsGoal: 115,
            totalFatsGoal: 75,
            totalProteinsGoal: 110,
          ),
        ),
      ),
    ),
  );

  testWidgets('every overshoot on the dashboard is visible', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // The overshoot widgets, not the clamped indicators they replaced.
    expect(find.byType(GoalRing), findsOneWidget);
    expect(find.byType(GoalProgressBar), findsNWidgets(3));

    // Carbs 250 of 115 is more than twice the goal: the ring and bars keep
    // that number rather than stopping at the target.
    final bars = tester
        .widgetList<GoalProgressBar>(find.byType(GoalProgressBar))
        .toList();
    expect(bars.first.value, 250);
    expect(bars.first.goal, 115);
    expect(GoalProgressBar.isOver(bars.first.value, bars.first.goal), isTrue);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/overshoot/home-overshoot-ru.png'),
    );
  });
}

class _FakeBreakdownUsecase extends Fake
    implements GetKcalGoalBreakdownUsecase {
  final KcalGoalBreakdownEntity breakdown;

  _FakeBreakdownUsecase(this.breakdown);

  @override
  Future<KcalGoalBreakdownEntity> getBreakdown() async => breakdown;
}
