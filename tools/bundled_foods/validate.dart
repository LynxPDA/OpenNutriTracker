/// Checks `assets/data/bundled_foods.json` and exits non-zero on a defect.
///
/// Run by `just bundled_foods` after the build, and by `just check_bundled_foods`
/// on its own. Every check here exists because a bad row ships to every user
/// and is not recoverable by an app update that does not also replace the
/// table.
library;

import 'dart:convert';
import 'dart:io';

import 'checks.dart';

const locales = ['en', 'ru', 'de', 'es', 'zh'];

const categories = {
  'grains',
  'vegetables',
  'fruit',
  'dairy',
  'meat',
  'fish',
  'eggs',
  'legumes',
  'nuts',
  'oils',
  'bakery',
  'dishes',
  'drinks',
  'sweets',
  'other',
};

/// A row this heavy is an oil or a pure fat, and a row this light is water.
/// Outside the range is a source defect, not a food.
const maxKcal = 950.0;

void main(List<String> args) {
  final file = File('assets/data/bundled_foods.json');
  if (!file.existsSync()) {
    stderr.writeln('missing ${file.path}');
    exit(1);
  }

  final root = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final foods = (root['foods'] as List).cast<Map<String, dynamic>>();
  final problems = <String>[];
  final ids = <String>{};
  final names = <String, String>{};
  var branded = 0;
  var withPhoto = 0;
  var withMicros = 0;
  final photoFiles = <String>{};

  for (final food in foods) {
    final id = food['id'] as String?;
    if (id == null || !id.startsWith('builtin:')) {
      problems.add('row without a builtin: id: $food');
      continue;
    }
    if (!ids.add(id)) problems.add('duplicate id: $id');
    if (!RegExp(r'^builtin:[a-z0-9_]+$').hasMatch(id)) {
      problems.add('id is not an ASCII slug: $id');
    }

    final row = (food['names'] as Map?)?.cast<String, dynamic>() ?? {};
    if (!row.containsKey('ru')) {
      problems.add('$id: no Russian name');
    }
    // A local brand is Russian-only on purpose. Anything else must be
    // translated, or a Spanish user is shown a Russian word.
    final isBrand = food['translated'] != true;
    if (isBrand) {
      branded++;
      if (row.length != 1) {
        problems.add(
          '$id: a brand name must stay Russian-only, found '
          '${row.keys.join(', ')}',
        );
      }
    } else {
      for (final locale in locales) {
        final value = row[locale];
        if (value is! String || value.trim().isEmpty) {
          problems.add('$id: missing "$locale" name');
        }
      }
    }

    for (final entry in row.entries) {
      final key = '${entry.key}:${normaliseName(entry.value as String)}';
      final previous = names[key];
      if (previous != null && previous != id) {
        problems.add(
          '$id: name "${entry.value}" (${entry.key}) already '
          'belongs to $previous',
        );
      }
      names[key] = id;
    }

    // A row may carry no category: most of the table was recovered row by row
    // and has only a name and the numbers, and nothing renders from the
    // category, so an absent one is a complete row. A present one has to be a
    // value the renderer knows.
    final category = food['category'];
    if (category != null && !categories.contains(category)) {
      problems.add('$id: unknown category "$category"');
    }

    double? number(String key) {
      final v = food[key];
      return v is num ? v.toDouble() : null;
    }

    final kcal = number('kcal');
    final protein = number('protein');
    final fat = number('fat');
    final carbs = number('carbs');
    final alcohol = number('alcohol') ?? 0;
    final fibre = number('fiber') ?? 0;
    if (kcal == null || protein == null || fat == null || carbs == null) {
      problems.add('$id: kcal/protein/fat/carbs are required');
      continue;
    }
    if (kcal < 0 || protein < 0 || fat < 0 || carbs < 0) {
      problems.add('$id: a negative macro');
    }
    if (kcal > maxKcal) problems.add('$id: $kcal kcal per 100 g');
    if (!macrosFit(protein, fat, carbs)) {
      final sum = protein + fat + carbs;
      problems.add('$id: macros sum to ${sum.toStringAsFixed(1)} g per 100 g');
    }
    // Two readings of the same row, because the table holds both kinds: a row
    // whose carbohydrate is a total with fibre inside it, and a row whose
    // carbohydrate is what the body absorbs with fibre reported beside it.
    // The two differ only by how fibre's 2 kcal/g is charged, and a row that
    // satisfies neither is the defect worth failing the build for.
    final asTotal = atwaterHolds(
      kcal: kcal,
      protein: protein,
      fat: fat,
      carbs: carbs,
      fibre: fibre,
      alcohol: alcohol,
    );
    final asAbsorbed = atwaterHolds(
      kcal: kcal,
      protein: protein,
      fat: fat,
      carbs: carbs + fibre,
      fibre: fibre,
      alcohol: alcohol,
    );
    if (!asTotal && !asAbsorbed) {
      final implied = atwaterKcal(
        protein: protein,
        fat: fat,
        carbs: carbs,
        fibre: fibre,
        alcohol: alcohol,
      );
      problems.add(
        '$id: Atwater ${implied.toStringAsFixed(0)} kcal vs '
        'stated ${kcal.toStringAsFixed(0)}',
      );
    }

    for (final entry in food.entries) {
      if (entry.key == 'photo') {
        withPhoto++;
        final path = 'assets/images/${entry.value}';
        photoFiles.add(path);
        continue;
      }
      if (const {
        'id',
        'category',
        'unit',
        'names',
        'translated',
        'kcal',
        'protein',
        'fat',
        'carbs',
      }.contains(entry.key)) {
        continue;
      }
      // Everything else is a micronutrient, and a micronutrient is a number.
      withMicros++;
      if (entry.value is! num || (entry.value as num) < 0) {
        problems.add('$id: ${entry.key} is not a non-negative number');
      }
    }
  }

  // A photo path that names no file is a row that renders an empty box.
  for (final path in photoFiles) {
    if (!File(path).existsSync()) {
      problems.add('photo is missing from disk: $path');
    }
  }

  if (problems.isEmpty) {
    final bytes = file.lengthSync();
    stdout.writeln(
      'ok: ${foods.length} foods '
      '($branded brand-only, $withPhoto with photo, $withMicros micronutrients), '
      '${(bytes / 1024).round()} KB',
    );
    return;
  }
  // Print the first 40: a table with a systemic defect produces thousands of
  // identical lines, and the first few say what went wrong.
  for (final p in problems.take(40)) {
    stderr.writeln(p);
  }
  if (problems.length > 40) {
    stderr.writeln('… and ${problems.length - 40} more');
  }
  stderr.writeln('\n${problems.length} problem(s)');
  exit(1);
}
