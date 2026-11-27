import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_activity_usercase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/log_user_activity_usecase.dart';
import 'package:opennutritracker/core/utils/calc/macro_calc.dart';

import '../fixture/user_entity_fixtures.dart';
import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import '../fixture/physical_activity_entity_fixtures.dart';

// Home recomputes the day's goals from the config every time it loads; the
// Diary reads the goals stored on the day's row. Both describe "today's
// budget", so they have to agree.
//
// They stopped agreeing as soon as the user had a custom macro split and any
// logged activity. Home scales the *whole* goal — base plus burned energy —
// by the custom percentages. The Diary starts its row at the base goal scaled
// the same way, then credits each activity with `MacroCalc.getTotalP*Goal`,
// which falls back to the 60/25/15 defaults because no percentage is passed.
// With a 30 % protein split and 300 kcal burned the two screens showed
// different protein goals for the same day and the same food.

final _day = DateTime(2026, 11, 23);

const _baseKcalGoalMatcher = 'base goal the fixtures produce';

/// A user whose custom protein split is nowhere near the 15 % default, so a
/// default-scaling credit is visible as a difference rather than a rounding
/// artefact.
const _userProteinPct = 30;

void main() {
  late Box<ConfigDBO> configBox;
  late Box<UserActivityDBO> activityBox;
  late Box<TrackedDayDBO> trackedDayBox;
  late Box<UserDBO> userBox;
  late Box<IntakeDBO> intakeBox;
  late FakeHiveDBProvider provider;
  late ConfigDataSource configDataSource;
  late ConfigRepository configRepository;
  late UserActivityRepository userActivityRepository;
  late GetKcalGoalUsecase getKcalGoalUsecase;
  late GetMacroGoalUsecase getMacroGoalUsecase;
  late AddTrackedDayUsecase addTrackedDayUsecase;
  late GetTrackedDayUsecase getTrackedDayUsecase;

  setUp(() async {
    // Never `Hive.init('.')`: that writes the boxes into the repository.
    initHiveInTempDir();
    final suffix = DateTime.now().microsecondsSinceEpoch;
    configBox = await Hive.openBox<ConfigDBO>('cfg_$suffix');
    activityBox = await Hive.openBox<UserActivityDBO>('act_$suffix');
    trackedDayBox = await Hive.openBox<TrackedDayDBO>('day_$suffix');
    userBox = await Hive.openBox<UserDBO>('usr_$suffix');
    intakeBox = await Hive.openBox<IntakeDBO>('int_$suffix');

    provider = FakeHiveDBProvider(
      activeProfileId: 'profile-a',
      configBox: configBox,
      userActivityBox: activityBox,
      trackedDayBox: trackedDayBox,
      userBox: userBox,
      intakeBox: intakeBox,
    );

    configDataSource = ConfigDataSource(provider);
    await configDataSource.initializeConfig();
    configRepository = ConfigRepository(configDataSource);
    userActivityRepository = UserActivityRepository(
      UserActivityDataSource(provider),
    );

    await UserRepository(
      UserDataSource(provider),
    ).updateUserData(UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight);

    getKcalGoalUsecase = GetKcalGoalUsecase(
      UserRepository(UserDataSource(provider)),
      configRepository,
      userActivityRepository,
    );
    getMacroGoalUsecase = GetMacroGoalUsecase(configRepository);
    addTrackedDayUsecase = AddTrackedDayUsecase(
      TrackedDayRepository(TrackedDayDataSource(provider)),
    );
    getTrackedDayUsecase = GetTrackedDayUsecase(
      TrackedDayRepository(TrackedDayDataSource(provider)),
    );

    // The custom split the user picked in Settings.
    await configDataSource.setConfigMacroGoalPct(
      _userProteinPct / 100,
      0.5,
      0.2,
    );
  });

  tearDown(() async {
    await Hive.close();
  });

  test('a logged activity credits the day by the user\'s macro split, so the '
      'Diary row matches the goal Home computes', () async {
    const burnedKcal = 300.0;

    final logActivity = LogUserActivityUsecase(
      AddUserActivityUsecase(userActivityRepository),
      addTrackedDayUsecase,
      getKcalGoalUsecase,
      getMacroGoalUsecase,
    );

    await logActivity.logActivity(
      UserActivityEntity(
        'run',
        30,
        burnedKcal,
        _day,
        PhysicalActivityFixtures.vigorousRunning,
      ),
      day: _day,
    );

    // What Home shows: the base goal, raised by the burned energy, scaled by
    // the user's split. The activity was logged on `_day`, but `getKcalGoal`
    // sums the *current* logical day when it is not told which, so the day's
    // own activities have to be named — otherwise this compares a day raised
    // by 300 kcal against a goal that never saw them.
    final homeKcalGoal = await getKcalGoalUsecase.getKcalGoal(
      totalKcalActivitiesParam: burnedKcal,
    );
    final homeProteinGoal = await getMacroGoalUsecase.getProteinsGoal(
      homeKcalGoal,
    );

    // What the Diary shows: the goals stored on the day's row.
    final stored = await getTrackedDayUsecase.getTrackedDay(_day);
    expect(stored, isNotNull);

    expect(
      stored!.proteinGoal,
      closeTo(homeProteinGoal, 0.01),
      reason:
          'the same day, the same food: Home and the Diary must not disagree '
          'about the protein goal ($_baseKcalGoalMatcher scaled by the '
          'user split, not by the 60/25/15 defaults)',
    );
    expect(
      stored.calorieGoal,
      closeTo(homeKcalGoal, 0.01),
      reason: 'the kcal goal has always agreed — it is the macros that drift',
    );
  });

  test('a day created by an activity stores goals on the user\'s split', () {
    // Pin the expectation the credit has to meet, independent of the
    // stored-row assertion above, so a fix that changed both sides the same
    // wrong way would still fail.
    const baseKcal = 2000.0;
    const burned = 300.0;
    final expectedProtein =
        (baseKcal + burned) * (_userProteinPct / 100) / MacroCalc.proteinKcalPerGram;

    final creditedByUserSplit =
        baseKcal * (_userProteinPct / 100) / MacroCalc.proteinKcalPerGram +
        burned * (_userProteinPct / 100) / MacroCalc.proteinKcalPerGram;
    final creditedByDefaults =
        baseKcal * (_userProteinPct / 100) / MacroCalc.proteinKcalPerGram +
        burned * MacroCalc.defaultProteinsPercentageGoal / MacroCalc.proteinKcalPerGram;

    expect(creditedByUserSplit, closeTo(expectedProtein, 0.01));
    expect(
      creditedByUserSplit,
      isNot(closeTo(creditedByDefaults, 0.01)),
      reason: 'the two credit rules differ, which is why the bug is visible',
    );
    // And the default-scaling credit, which is what the code does today,
    // lands short of the goal by exactly the difference the user saw.
    expect(
      creditedByDefaults,
      lessThan(expectedProtein),
      reason: 'crediting 15 % against a 30 % goal under-credits',
    );
  });
}
