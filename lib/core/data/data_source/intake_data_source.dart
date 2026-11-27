import 'package:collection/collection.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/box_upsert.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/meal_identity.dart';

class IntakeDataSource {
  final log = Logger('IntakeDataSource');
  final HiveDBProvider _db;

  IntakeDataSource(this._db);

  Box<IntakeDBO> get _intakeBox => _db.intakeBox;

  Future<void> addIntake(IntakeDBO intakeDBO) async {
    log.fine('Adding new intake item to db');
    await _intakeBox.add(intakeDBO);
  }

  /// Upserts by [IntakeDBO.id]: an intake whose id is already stored
  /// replaces it, so importing a bundle twice leaves one copy (#1357).
  /// Where a bundle holds an id twice the first row wins — the old edit
  /// rewrote the first copy in place. A row with a blank id gets one
  /// derived from its content first ([withContentIds]).
  Future<void> upsertAllIntakes(List<IntakeDBO> intakeDBOList) async {
    log.fine('Upserting intake items into db');
    await _intakeBox.upsertAllBy(
      withContentIds(
        intakeDBOList,
        idOf: (dbo) => dbo.id,
        contentOf: _contentOf,
        withId: (dbo, id) => IntakeDBO(
          id: id,
          unit: dbo.unit,
          amount: dbo.amount,
          type: dbo.type,
          meal: dbo.meal,
          dateTime: dbo.dateTime,
        ),
      ),
      (dbo) => isBlankId(dbo.id) ? null : dbo.id,
      winner: UpsertWinner.first,
    );
  }

  /// What a blank-id intake's derived id is made of: when, which meal
  /// slot, how much of which food. These fields are in every export ever
  /// written. The nutriments are left out — the import rescales old Open
  /// Food Facts values (#1152), so they are not a fixed property of the
  /// backup row — and two rows that differ only there still both stay, as
  /// any two equal rows do. Changing this list moves every derived id, and
  /// re-importing an old backup would then duplicate its blank-id rows.
  static List<String?> _contentOf(IntakeDBO dbo) => [
    dbo.dateTime.toIso8601String(),
    dbo.type.name,
    contentNumber(dbo.amount),
    dbo.unit,
    dbo.meal.source.name,
    dbo.meal.code,
    dbo.meal.name,
    dbo.meal.brands,
  ];

  Future<void> deleteIntakeFromId(String intakeId) async {
    log.fine('Deleting intake item from db');
    final toDelete =
        _intakeBox.values.where((dbo) => dbo.id == intakeId).toList();
    for (final element in toDelete) {
      await element.delete();
    }
  }

  /// Applies [fields] to every stored copy of [intakeId], so an install
  /// the old import doubled (#1357) ends up with copies that agree.
  Future<IntakeDBO?> updateIntake(
    String intakeId,
    Map<String, dynamic> fields,
  ) async {
    log.fine(
      'Updating intake $intakeId with fields ${fields.toString()} in db',
    );
    final copies = _intakeBox
        .toMap()
        .entries
        .where((entry) => entry.value.id == intakeId)
        .toList();
    if (copies.isEmpty) {
      log.fine('Cannot update intake $intakeId as it is non existent');
      return null;
    }
    for (final copy in copies) {
      copy.value.amount = fields['amount'] ?? copy.value.amount;
    }
    await _intakeBox.putAll({for (final copy in copies) copy.key: copy.value});
    return _intakeBox.get(copies.first.key);
  }

  Future<IntakeDBO?> getIntakeById(String intakeId) async {
    return _intakeBox.values.firstWhereOrNull(
      (intake) => intake.id == intakeId,
    );
  }

  Future<List<IntakeDBO>> getAllIntakes() async {
    return _intakeBox.values.toList();
  }

  /// Intakes of [intakeType] filed under the calendar day [day].
  ///
  /// [day] is a day label — the date the user is looking at — not a
  /// moment in time. #139: when a non-zero day-start offset is
  /// configured, an entry logged before that time rolls into the
  /// previous day; the label itself must stay put (#586). The follow-up
  /// to #139 adds a minutes companion, which composes additively into a
  /// single total-minutes value here. A zero total offset reduces to the
  /// original wall-clock-day behaviour.
  Future<List<IntakeDBO>> getAllIntakesByDate(
    IntakeTypeDBO intakeType,
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async {
    final totalMinutes = DayBoundaryCalc.totalMinutesOf(
      dayStartOffsetHours,
      dayStartOffsetMinutes,
    );
    return _intakeBox.values
        .where(
          (intake) =>
              DayBoundaryCalc.isMomentInLogicalDayMinutes(
                day,
                intake.dateTime,
                totalMinutes,
              ) &&
              intake.type == intakeType,
        )
        .toList();
  }

  /// The foods the user logged before, newest first, one row per food.
  ///
  /// **A food is its barcode, else its name — never a generated id.** Quick
  /// Add stamps a fresh UUID into `meal.code` for every entry
  /// (`IdGenerator.getUniqueID`), and this used to key on `code ?? name`, so
  /// five "Шаурма" quick adds produced five separate rows and none of them
  /// merged with a saved "Шаурма". [mealDraftKey] folds that id away and
  /// normalises the name (case, whitespace, `ё → е`), so one food is one row
  /// and the newest copy stands for it.
  ///
  /// Two products that really are different still stay apart: a barcode is
  /// never folded, so two brands both called "Молоко" keep their own rows.
  /// Whether [candidate] should replace [current] as the row kept for one
  /// food.
  ///
  /// A copy the library holds wins, because that is the one the user
  /// maintains: a draft typed weeks ago keeps the numbers it was typed with,
  /// and the user may have corrected the saved one since. Everything else
  /// keeps the newest, which is the copy the person last ate.
  bool _ranksAbove(IntakeDBO candidate, IntakeDBO current) {
    final library = _libraryCodes();
    final candidateSaved = library.contains(candidate.meal.code);
    final currentSaved = library.contains(current.meal.code);
    return candidateSaved && !currentSaved;
  }

  /// The codes of the meals the library holds.
  ///
  /// A generated id cannot be told from a saved one by shape alone -- both are
  /// UUIDs -- so the library itself is what says which is which.
  Set<String> _libraryCodes() {
    try {
      return {
        for (final meal in _db.customMealBox.values)
          if (meal.code != null) meal.code!,
      };
    } catch (_) {
      // No library box in this context. "Not saved" is the safe answer: every
      // row then falls back to the newest-wins order.
      return const {};
    }
  }

  Future<List<IntakeDBO>> getRecentlyAddedIntake({int number = 100000}) async {
    final intakeList = _intakeBox.values.toList();

    // newest first, so the first row seen for a food is the one to keep
    intakeList.sort((a, b) => (-1) * a.dateTime.compareTo(b.dateTime));

    // The row kept for a food is the library's copy when there is one, not
    // simply the newest: a draft typed weeks ago keeps the numbers it was
    // typed with, and the user may have corrected the library since. Offering
    // the draft would quietly re-log the old calories.
    final kept = <String, IntakeDBO>{};
    final ordered = <IntakeDBO>[];
    for (final intake in intakeList) {
      final key = mealDraftKey(
        code: intake.meal.code,
        name: intake.meal.name,
      );
      // A meal identified by neither cannot be collapsed with anything;
      // dropping it would be worse than repeating it.
      if (key == null) {
        ordered.add(intake);
        continue;
      }
      final existing = kept[key];
      if (existing == null) {
        kept[key] = intake;
        ordered.add(intake);
        continue;
      }
      // A real code -- a barcode or a library id -- outranks a draft's
      // generated one. The newer of two equals is already the one kept.
      if (_ranksAbove(intake, existing)) {
        final at = ordered.indexOf(existing);
        kept[key] = intake;
        ordered[at] = intake;
      }
    }

    return ordered.take(number).toList();
  }

  Future<List<IntakeDBO>> getCustomMealIntakes() async {
    return _intakeBox.values.where((dbo) => dbo.meal.source == MealSourceDBO.custom).toList();
  }

  /// Replace the denormalised [MealDBO] snapshot on every intake whose
  /// `(meal.code ?? meal.name)` matches [fromMealKey] *and* whose meal source
  /// is custom. Used by the custom-meal merge flow: callers compute the
  /// kcal/macro deltas before invoking this and apply them to TrackedDay
  /// totals separately.
  ///
  /// Returns the list of `(oldIntake, newIntake)` pairs that were rewritten,
  /// so the caller can recompute totals from the diff.
  Future<List<(IntakeDBO, IntakeDBO)>> remapCustomMealOnIntakes({
    required String fromMealKey,
    required MealDBO toMeal,
  }) => _rewriteCustomMeal(_intakeBox, fromMealKey, (_) => toMeal);

  /// Moves the entries logged with the custom meal known as [fromMealKey]
  /// to [toMeal]'s identity — its barcode, or its name when it has none —
  /// in every profile: the active one and each other one in the registry.
  /// Returns how many entries moved.
  ///
  /// Only the meal's `code` and `name` change. Each entry keeps the rest of
  /// the meal as it was logged, its nutrients included, the way an edit
  /// that keeps the identity leaves past entries alone; so no tracked-day
  /// total changes either.
  ///
  /// The custom-meal library is shared by every profile while each logs its
  /// own entries, so an edit in one profile changes the meal behind the
  /// others' entries too (#1417). Run it under the tracked-day lock, which
  /// excludes a profile switch, so the active box is the same throughout.
  ///
  /// All or nothing: every profile's box is opened before any entry is
  /// rewritten, and a write that fails puts back the entries already
  /// rewritten, so a failed move leaves no entry on an identity the library
  /// does not have.
  Future<int> moveCustomMealInEveryProfile({
    required String fromMealKey,
    required MealDBO toMeal,
  }) async {
    MealDBO moved(MealDBO logged) => MealDBO(
      code: toMeal.code,
      name: toMeal.name,
      brands: logged.brands,
      thumbnailImageUrl: logged.thumbnailImageUrl,
      mainImageUrl: logged.mainImageUrl,
      url: logged.url,
      mealQuantity: logged.mealQuantity,
      mealUnit: logged.mealUnit,
      servingQuantity: logged.servingQuantity,
      servingUnit: logged.servingUnit,
      servingSize: logged.servingSize,
      nutriments: logged.nutriments,
      source: logged.source,
      localImagePath: logged.localImagePath,
      detailed: logged.detailed,
      backendSource: logged.backendSource,
      machineTranslatedName: logged.machineTranslatedName,
      dataVersion: logged.dataVersion,
    );

    final suffixes = [
      for (final profile in _db.profileBox.values)
        if (profile.id != _db.activeProfileId) profile.boxSuffix,
    ];
    final opened = <String>[];
    try {
      final boxes = [_intakeBox];
      for (final suffix in suffixes) {
        boxes.add(
          await _db.openScopedBox<IntakeDBO>(
            HiveDBProvider.intakeBoxName,
            suffix,
          ),
        );
        opened.add(suffix);
      }
      final undo = <Future<void> Function()>[];
      try {
        var count = 0;
        for (final box in boxes) {
          count += (await _rewriteCustomMeal(
            box,
            fromMealKey,
            moved,
            undo: undo,
          )).length;
        }
        return count;
      } catch (_) {
        for (final step in undo.reversed) {
          await step();
        }
        rethrow;
      }
    } finally {
      for (final suffix in opened) {
        await _db.closeScopedBox<IntakeDBO>(
          HiveDBProvider.intakeBoxName,
          suffix,
        );
      }
    }
  }

  /// Gives every custom-meal intake in [box] logged as [fromMealKey] the
  /// meal [rewrite] makes of its own, keeping the rest of the intake. Each
  /// rewrite adds a step to [undo] that puts the intake back.
  static Future<List<(IntakeDBO, IntakeDBO)>> _rewriteCustomMeal(
    Box<IntakeDBO> box,
    String fromMealKey,
    MealDBO Function(MealDBO logged) rewrite, {
    List<Future<void> Function()>? undo,
  }) async {
    final rewrites = <(IntakeDBO, IntakeDBO)>[];
    final entries = box.toMap().entries.toList();
    for (final entry in entries) {
      final dbo = entry.value;
      if (dbo.meal.source != MealSourceDBO.custom) continue;
      final key = dbo.meal.code ?? dbo.meal.name;
      if (key != fromMealKey) continue;
      final updated = IntakeDBO(
        id: dbo.id,
        unit: dbo.unit,
        amount: dbo.amount,
        type: dbo.type,
        meal: rewrite(dbo.meal),
        dateTime: dbo.dateTime,
      );
      await box.put(entry.key, updated);
      undo?.add(() => box.put(entry.key, dbo));
      rewrites.add((dbo, updated));
    }
    return rewrites;
  }
}
