import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/utils/local_meal_matcher.dart';
import 'package:opennutritracker/core/utils/meal_identity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';

part 'recent_meal_event.dart';

part 'recent_meal_state.dart';

class RecentMealBloc extends Bloc<RecentMealEvent, RecentMealState> {
  final log = Logger('RecentMealBloc');

  final GetIntakeUsecase _getIntakeUsecase;
  final GetConfigUsecase _getConfigUsecase;

  /// Null in a test that only exercises filtering or loading: with no
  /// library to compare against, the custom-meal filter is skipped and the
  /// snapshot is the diary as stored. Production always passes both.
  final CustomMealDataSource? _customMealDataSource;
  final RecipeDataSource? _recipeDataSource;

  /// The recent history and unit preference from the last read of storage.
  /// Loading recents copies and sorts the whole intake box, so keystrokes
  /// filter this snapshot in memory instead of re-reading it per character.
  /// Kept as a future so a keystroke that arrives while a load is still
  /// running waits for that load rather than starting a second one.
  Future<_RecentSnapshot>? _snapshot;

  RecentMealBloc(
    this._getIntakeUsecase,
    this._getConfigUsecase, [
    this._customMealDataSource,
    this._recipeDataSource,
  ]) : super(RecentMealInitial()) {
    on<LoadRecentMealEvent>((event, emit) async {
      _snapshot = null;
      await _emitFiltered(event.searchString, emit);
    });
    // Newest keystroke wins: an older one still waiting on the first load
    // must not overwrite the newer filter when that load completes.
    on<RecentMealSearchChangedEvent>(
      (event, emit) => _emitFiltered(event.searchString, emit),
      transformer: restartable(),
    );
  }

  Future<void> _emitFiltered(
    String searchString,
    Emitter<RecentMealState> emit,
  ) async {
    // Only blank to the spinner when storage actually has to be read; an
    // in-memory filter is instant and would just flicker.
    if (_snapshot == null) emit(RecentMealLoadingState());
    try {
      final snapshot = await (_snapshot ??= _loadSnapshot());
      if (emit.isDone) return;
      final query = searchString.toLowerCase();
      final matches = query.isEmpty
          ? snapshot.intakes
          : snapshot.intakes.where(matchesSearchString(query));
      emit(
        RecentMealLoadedState(
          recentMeals: matches.map((intake) => intake.meal).toList(),
          usesImperialUnits: snapshot.usesImperialUnits,
        ),
      );
    } catch (error) {
      log.severe(error);
      // Forget the failed read so Retry (or the next keystroke) tries again.
      _snapshot = null;
      if (!emit.isDone) emit(RecentMealFailedState());
    }
  }

  /// The intake rows that may appear in Recent.
  ///
  /// Recent is a list of foods to log again, and it used to be built straight
  /// from the diary — so a Quick Add row typed once ("Шаурма", 250 g) sat in
  /// it forever, and an inexact AI resolution would have filled it with rows
  /// nobody chose. The row is kept only when the same food is reachable from
  /// a source the user can point at: their own library or a recipe. That is
  /// the same rule Search follows, so the two lists agree about what is a
  /// food and what was a one-off entry.
  ///
  /// Order is untouched: the intake list is already most-recent-first, and
  /// filtering preserves it.
  Future<List<IntakeEntity>> _snapshotFiltered() async {
    final recentIntake = await _getIntakeUsecase.getRecentIntake();
    final customMeals = _customMealDataSource;
    final recipes = _recipeDataSource;
    if (customMeals == null || recipes == null) return recentIntake;

    final libraryKeys = customMeals
        .getAllCustomMeals()
        .map((dbo) => mealIdentity(dbo.code, dbo.name))
        .whereType<String>()
        .toSet();
    final recipeKeys = recipes
        .getAllRecipes()
        .map(
          (dbo) => mealIdentity(
            RecipeEntity.fromDBO(dbo).toMealEntity().code,
            RecipeEntity.fromDBO(dbo).toMealEntity().name,
          ),
        )
        .whereType<String>()
        .toSet();

    return recentIntake.where((intake) {
      final meal = intake.meal;
      // Only the user's own tiers are checkable here: an OFF or built-in row
      // is a database record, not something a Quick Add produces, and it
      // stays reachable through search even when no template exists.
      if (meal.source != MealSourceEntity.custom) return true;
      final key = mealIdentity(meal.code, meal.name);
      if (key == null) return false;
      return libraryKeys.contains(key) || recipeKeys.contains(key);
    }).toList();
  }

  Future<_RecentSnapshot> _loadSnapshot() async {
    final config = await _getConfigUsecase.getConfig();
    final recentIntake = await _snapshotFiltered();
    return _RecentSnapshot(recentIntake, config.usesImperialFoodUnits);
  }

  bool Function(IntakeEntity) matchesSearchString(String searchString) {
    // The same matcher Search uses, not a `contains` of its own: Recent and
    // Search sit next to each other in the same sheet, and a user typing
    // "колбаса копченая" got the row from Search and not from Recent because
    // only one of them folded ё or an ending.
    final query = searchString.trim().toLowerCase();
    return (intake) => mealMatchesQuery(
      name: intake.meal.name,
      brands: intake.meal.brands,
      query: query,
    );
  }
}

class _RecentSnapshot {
  final List<IntakeEntity> intakes;
  final bool usesImperialUnits;

  const _RecentSnapshot(this.intakes, this.usesImperialUnits);
}
