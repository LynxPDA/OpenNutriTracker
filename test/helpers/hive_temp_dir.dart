import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'hive_test_setup.dart';

/// A Hive home that does not outlive the test that opened it.
///
/// Two things went wrong with `Hive.init('.')` in a `tearDown`. The
/// directory was the repository root, so every run left `*.hive` files beside
/// the source (one per box, named after the box plus a timestamp when the
/// test made the name unique). And the usual teardown called `Hive.close()`
/// before `Hive.deleteFromDisk()`: `close` deregisters each box, so the
/// delete then found nothing to delete and the file stayed on disk whether or
/// not the test passed.
///
/// This hands the test its own temporary directory and deletes it afterwards,
/// with no close/delete order to get wrong. Use it in `setUp`:
///
/// ```dart
/// setUp(() async {
///   setUpHiveTempDir();
/// });
/// ```
///
/// The directory is created fresh per call and removed in `addTearDown`, so
/// boxes from one test can never be read by the next.
void setUpHiveTempDir() {
  final dir = Directory.systemTemp.createTempSync('ont_hive_');
  // Hive.init takes the path and creates its own files inside it.
  Hive.init(dir.path);
  addTearDown(() async {
    // Closing is not needed and actively unhelpful before deletion: it drops
    // the boxes from Hive's registry, which is what used to leave the files
    // behind. Deleting the directory removes them either way, and doing it by
    // directory rather than box name also catches boxes a test forgot to
    // delete itself.
    try {
      await Hive.close();
    } catch (_) {
      // A test may have already closed or deleted its boxes.
    }
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // A box still holding a handle on Windows; harmless in a temp dir.
    }
  });
  registerHiveAdaptersOnce();
}
