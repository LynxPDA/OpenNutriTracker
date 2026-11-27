import 'package:hive_ce/hive.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/dbo/bundled_food_override_dbo.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';

/// The user's corrections to the food table that ships in the APK, kept as a
/// box plus an in-memory map.
///
/// The map exists because the join is on the hot path: every row of a search
/// result and every row of the base-food list asks "is this one corrected?".
/// Reading Hive per row would put a box lookup inside a list builder; the map
/// is rebuilt on write instead, so reads stay O(1) and a correction is a
/// handful of microseconds.
///
/// The store is **per-profile**, beside the favourite meals: a correction is
/// one person's opinion about a food, like a star, not shared reference data
/// the way the custom-meal and recipe libraries are.
class BundledFoodOverrideDataSource {
  static const boxName = HiveDBProvider.bundledFoodOverrideBoxName;

  final log = Logger('BundledFoodOverrideDataSource');
  final HiveDBProvider _db;

  BundledFoodOverrideDataSource(this._db);

  /// Keyed by `builtin:<slug>`. Null until [load] runs, which is what tells a
  /// caller the map is not warm yet rather than that nothing is corrected.
  Map<String, BundledFoodOverrideDBO>? _byId;

  Box<BundledFoodOverrideDBO> get _box => _db.bundledFoodOverrideBox;

  /// Reads the box into the map. Idempotent, so every caller may ask.
  Future<void> load() async {
    if (_byId != null) return;
    _byId = {for (final row in _box.values) row.builtinId: row};
  }

  /// Drops the map so the next [load] re-reads. Called when the active
  /// profile changes: the box under the getter is a different one now, and a
  /// warm map would otherwise answer for the person who just left.
  void invalidate() {
    _byId = null;
  }

  bool get isLoaded => _byId != null;

  /// The correction for [builtinId], or null when the user changed nothing.
  BundledFoodOverrideDBO? overrideFor(String builtinId) => _byId?[builtinId];

  /// How many rows the user has corrected — a count for Settings, not a
  /// setting.
  int get count => _byId?.length ?? 0;

  Iterable<BundledFoodOverrideDBO> get all => _byId?.values ?? const [];

  /// Writes [override], or deletes the row when it changes nothing.
  ///
  /// An all-null overlay is a delete, which is what makes "reset to factory"
  /// one code path instead of two: the caller resets by writing an empty
  /// override and does not have to know that is a deletion.
  Future<void> save(BundledFoodOverrideDBO override) async {
    await load();
    if (override.isEmpty) {
      await remove(override.builtinId);
      return;
    }
    await _box.put(override.builtinId, override);
    _byId![override.builtinId] = override;
  }

  Future<void> remove(String builtinId) async {
    await load();
    await _box.delete(builtinId);
    _byId!.remove(builtinId);
  }

  /// Replaces the whole store, used by import.
  ///
  /// [keepPhotosOf] is the set of ids the recipient already had a photo for:
  /// an import must not overwrite the recipient's own picture with the
  /// sender's, and must not delete it either. Everything else about the
  /// incoming row wins, because the person importing asked for those numbers.
  Future<void> replaceFromImport(
    Iterable<BundledFoodOverrideDBO> overrides, {
    Set<String> keepPhotosOf = const {},
  }) async {
    await load();
    for (final incoming in overrides) {
      final existing = _byId![incoming.builtinId];
      final merged = existing == null || keepPhotosOf.contains(incoming.builtinId)
          ? incoming.copyWith(
              localImagePath: existing?.localImagePath,
              clearLocalImagePath: existing == null && incoming.localImagePath == null,
            )
          : incoming;
      await save(merged);
    }
  }

  /// Every user-attached photo this store references, so an export can put
  /// the bytes in the zip instead of a dangling path.
  List<String> get imagePaths => [
    for (final row in all)
      if (row.localImagePath != null) row.localImagePath!,
  ];
}
