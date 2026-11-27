part of 'diary_bloc.dart';

abstract class DiaryState extends Equatable {
  const DiaryState();
}

class DiaryInitial extends DiaryState {
  @override
  List<Object> get props => [];
}

class DiaryLoadingState extends DiaryState {
  @override
  List<Object?> get props => [];
}

class DiaryLoadedState extends DiaryState {
  final Map<String, TrackedDayEntity> trackedDayMap;
  final bool usesImperialUnits;
  final bool showMealMacros;
  final bool showActivityTracking;

  /// Whether Settings → Display has micronutrients switched on.
  ///
  /// The Diary's panel is the same information the meal detail shows, so one
  /// switch has to govern both: an off switch that left the panel in place on
  /// one screen and removed it on the other read as a broken setting (#237).
  final bool showMicronutrients;

  /// The keys of the days with at least one entry logged, which are the
  /// days the calendar marks.
  final Set<String> daysWithEntries;

  const DiaryLoadedState(
    this.trackedDayMap,
    this.usesImperialUnits, {
    this.showMealMacros = true,
    this.showActivityTracking = true,
    this.showMicronutrients = false,
    this.daysWithEntries = const {},
  });

  @override
  List<Object?> get props => [
        trackedDayMap,
        usesImperialUnits,
        showMealMacros,
        showActivityTracking,
        showMicronutrients,
        daysWithEntries,
      ];
}
