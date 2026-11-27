import 'dart:io';

import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/hive_registrar.g.dart';

/// Process-wide flag — Hive's TypeRegistry is shared across all tests in
/// the same `flutter test` run, so calling `Hive.registerAdapter(...)`
/// twice with the same typeId throws. This guard makes the call
/// idempotent so test files can use it freely from setUp.
bool _hiveAdaptersRegistered = false;

/// Registers every DBO adapter via the generated [HiveRegistrar] extension
/// in `hive_registrar.g.dart`. Safe to call from any test's setUp — the
/// first call registers, subsequent calls are no-ops.
///
/// Prefer this over hand-listing the adapters a specific test "needs":
/// the hand-list silently rots when new DBO types are added (the
/// CaloriesProfileDBO outage on develop was exactly that bug class), and
/// you only learn about it when something throws at write time.
void registerHiveAdaptersOnce() {
  if (_hiveAdaptersRegistered) return;
  Hive.registerAdapters();
  _hiveAdaptersRegistered = true;
}

/// Temp directories this test process has handed to Hive.
///
/// The list is deliberately never cleared: a `setUpAll` suite reopens boxes
/// after `closeHive` has run, Hive recreates the path, and the final teardown
/// still has to know about it.
final List<Directory> _hiveTempDirs = <Directory>[];

/// Points Hive at a fresh temporary directory and registers the adapters.
///
/// `Hive.init('.')` in a test writes `*.hive` files into the repository root,
/// where they survive the run. This gives each test its own directory instead.
void initHiveInTempDir() {
  final dir = Directory.systemTemp.createTempSync('ont_hive_');
  _hiveTempDirs.add(dir);
  Hive.init(dir.path);
  registerHiveAdaptersOnce();
}

/// Closes Hive and deletes every directory [initHiveInTempDir] created.
///
/// Call from `tearDown`, never from `addTearDown`: `addTearDown` callbacks run
/// *before* the test's own `tearDown`, so a suite that reopens boxes there is
/// still holding an open box when this runs.
Future<void> closeHive() async {
  try {
    await Hive.close();
  } catch (_) {
    // An already-closed box is not a reason to leak the directory.
  }
  for (final dir in _hiveTempDirs) {
    // Only ever a directory this helper created, and never one that resolves
    // to the process working directory.
    if (!dir.existsSync()) continue;
    if (dir.path == '.' || dir.path.isEmpty) continue;
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {
      // A locked file left behind must not fail the test that just passed.
    }
  }
}
