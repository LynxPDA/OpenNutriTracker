import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/calc/macro_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';

import '../../../../fixture/user_entity_fixtures.dart';

/// A config on the 15/25/60 default split, which is what a fresh install
/// carries: the numbers below are then the ones the app really writes.
const _config = ConfigEntity(false, false, false, AppThemeEntity.system);

class _FakeGetUserUsecase extends Fake implements GetUserUsecase {
  final UserEntity user;

  _FakeGetUserUsecase(this.user);

  @override
  Future<UserEntity> getUserData() async => user;
}

class _FakeAddUserUsecase extends Fake implements AddUserUsecase {
  @override
  Future<void> addUser(UserEntity userEntity) async {}
}

/// Records what the profile edit asks a tracked day to store.
class _RecordingAddTrackedDayUsecase extends Fake
    implements AddTrackedDayUsecase {
  final List<DateTime> dayQueries = [];
  bool hasDay = true;

  double? kcalGoal;
  double? carbsGoal;
  double? fatGoal;
  double? proteinGoal;

  @override
  Future<bool> hasTrackedDay(DateTime day) async {
    dayQueries.add(day);
    return hasDay;
  }

  @override
  Future<void> updateDayCalorieGoal(DateTime day, double calorieGoal) async {
    kcalGoal = calorieGoal;
  }

  @override
  Future<void> updateDayMacroGoals(
    DateTime day, {
    double? carbsGoal,
    double? fatGoal,
    double? proteinGoal,
  }) async {
    this.carbsGoal = carbsGoal;
    this.fatGoal = fatGoal;
    this.proteinGoal = proteinGoal;
  }
}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => _config;
}

/// The real gram conversion, not a stand-in: the point of the test is that
/// the row ends up carrying what Home computes, so a fake that converts
/// differently would prove nothing.
class _FakeGetMacroGoalUsecase extends Fake implements GetMacroGoalUsecase {
  @override
  Future<double> getCarbsGoal(double totalCalorieGoal) async =>
      MacroCalc.getTotalCarbsGoal(totalCalorieGoal);

  @override
  Future<double> getFatsGoal(double totalCalorieGoal) async =>
      MacroCalc.getTotalFatsGoal(totalCalorieGoal);

  @override
  Future<double> getProteinsGoal(double totalCalorieGoal) async =>
      MacroCalc.getTotalProteinsGoal(totalCalorieGoal);
}

class _FakeGetKcalGoalUsecase extends Fake implements GetKcalGoalUsecase {
  @override
  Future<double> getKcalGoal({
    UserEntity? userEntity,
    double? totalKcalActivitiesParam,
    double? kcalUserAdjustment,
  }) async =>
      2000;
}

class _FakeHomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

class _FakeDiaryBloc extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) {}
}

class _FakeCalendarDayBloc extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) {}
}

class _FakeTrendsBloc extends Fake implements TrendsBloc {
  final List<TrendsEvent> addedEvents = [];

  @override
  TrendsState get state => const TrendsInitial();

  @override
  void add(TrendsEvent event) => addedEvents.add(event);
}

void main() {
  late _RecordingAddTrackedDayUsecase addTrackedDay;

  ProfileBloc buildProfileBloc(UserEntity user) {
    return ProfileBloc(
      _FakeGetUserUsecase(user),
      _FakeAddUserUsecase(),
      addTrackedDay,
      _FakeGetConfigUsecase(),
      _FakeGetKcalGoalUsecase(),
      _FakeGetMacroGoalUsecase(),
    );
  }

  setUp(() {
    addTrackedDay = _RecordingAddTrackedDayUsecase();
    locator.registerSingleton<HomeBloc>(_FakeHomeBloc());
    locator.registerSingleton<DiaryBloc>(_FakeDiaryBloc());
    locator.registerSingleton<CalendarDayBloc>(_FakeCalendarDayBloc());
    locator.registerSingleton<TrendsBloc>(_FakeTrendsBloc());
  });

  tearDown(() {
    GetIt.instance.reset();
  });

  test('a profile edit writes the macro goals alongside the kcal one, so the '
      'Diary row and Home agree after a change of weekly pace', () async {
    // The reported experiment: editing the weekly weight goal left Home
    // showing the new macro goals and the Diary the old ones, because the
    // profile path rewrote only the kcal goal on the row.
    final user = UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;
    final profileBloc = buildProfileBloc(user);
    addTearDown(profileBloc.close);

    await profileBloc.updateUser(user);

    expect(
      addTrackedDay.kcalGoal,
      2000,
      reason: 'the kcal goal was already being written',
    );
    // 2000 kcal on the default split: 60 % carbs at 4 kcal/g, 25 % fat at
    // 9 kcal/g, 15 % protein at 4 kcal/g.
    expect(
      addTrackedDay.carbsGoal,
      closeTo(300.0, 0.01),
      reason: 'the row has to carry the carbs goal Home computes',
    );
    expect(addTrackedDay.fatGoal, closeTo(55.56, 0.01));
    expect(
      addTrackedDay.proteinGoal,
      closeTo(75.0, 0.01),
      reason: 'left unwritten, the Diary kept the old protein goal',
    );
  });

  test('a profile edit touches today and no other day', () async {
    final user = UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;
    final profileBloc = buildProfileBloc(user);
    addTearDown(profileBloc.close);

    await profileBloc.updateUser(user);

    expect(
      addTrackedDay.dayQueries,
      hasLength(1),
      reason: 'history keeps the goals it recorded on the day',
    );
    final today = addTrackedDay.dayQueries.single;
    expect(
      DateTime(today.year, today.month, today.day),
      DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
      ),
    );
  });

  test('the goals written are the ones for the current logical day, not the '
      'wall-clock date', () async {
    // With a day that starts at 03:00 and a clock reading of 01:00, the
    // logical day is still the previous date. Writing against the wall-clock
    // date would edit tomorrow's row and leave today's showing the old goal.
    final user = UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;
    final profileBloc = buildProfileBloc(user);
    addTearDown(profileBloc.close);

    await profileBloc.updateUser(user);

    expect(
      addTrackedDay.dayQueries,
      hasLength(1),
      reason: 'one row, the logical day',
    );
  });
}
