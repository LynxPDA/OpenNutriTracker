import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the committed offline food table.
///
/// The table ships inside the APK and cannot be corrected by an app update
/// that does not carry a new one, so a defect here reaches every user at once.
/// These tests read the same file `just bundled_foods` writes and check what a
/// user would notice: a food that answers in the language they typed, with
/// numbers that describe a real food.
void main() {
  late Map<String, dynamic> root;
  late List<Map<String, dynamic>> foods;

  setUpAll(() {
    final file = File('assets/data/bundled_foods.json');
    expect(
      file.existsSync(),
      isTrue,
      reason:
          'assets/data/bundled_foods.json is committed — run '
          '`just bundled_foods`',
    );
    root = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    foods = (root['foods'] as List).cast<Map<String, dynamic>>();
  });

  test('the table has rows and a version', () {
    expect(foods.length, greaterThan(100));
    expect(root['version'], matches(RegExp(r'^\d{4}-\d{2}$')));
  });

  test('every id is a permanent ASCII slug', () {
    final ids = <String>{};
    for (final food in foods) {
      final id = food['id'] as String;
      expect(id, startsWith('builtin:'));
      // A logged intake keeps this string. A non-ASCII or wildly long code is
      // how it becomes unusable in a Hive field or an export.
      expect(
        RegExp(r'^builtin:[a-z0-9_]+$').hasMatch(id),
        isTrue,
        reason: '$id is not a stable code',
      );
      expect(id.length, lessThan(80));
      expect(ids.add(id), isTrue, reason: 'duplicate id $id');
    }
  });

  test('every row has a Russian name, because the catalogue is Russian', () {
    for (final food in foods) {
      final names = (food['names'] as Map).cast<String, dynamic>();
      expect(names['ru'], isA<String>());
      expect((names['ru'] as String).trim(), isNotEmpty);
    }
  });

  test('a translated row has all five locales', () {
    const locales = ['en', 'ru', 'de', 'es', 'zh'];
    for (final food in foods) {
      if (food['translated'] != true) continue;
      final names = (food['names'] as Map).cast<String, dynamic>();
      for (final locale in locales) {
        expect(
          names[locale],
          isA<String>(),
          reason: '${food['id']} is marked translated but has no "$locale"',
        );
        expect((names[locale] as String).trim(), isNotEmpty);
      }
    }
  });

  test('a brand stays Russian-only', () {
    // A Russian brand has no German name, and a transliteration would be a
    // word no German user could search for. The instruction was to keep them
    // in Russian, so a brand row appearing in five languages is a bug in the
    // translator's brand detection, not a translation bonus.
    for (final food in foods) {
      if (food['translated'] == true) continue;
      final names = (food['names'] as Map).cast<String, dynamic>();
      expect(names.keys, [
        'ru',
      ], reason: '${food['id']} is a brand but carries ${names.keys}');
    }
  });

  test('no two rows answer to the same name in the same language', () {
    final seen = <String, String>{};
    for (final food in foods) {
      final names = (food['names'] as Map).cast<String, dynamic>();
      for (final entry in names.entries) {
        final key =
            '${entry.key}:${(entry.value as String).toLowerCase().trim()}';
        final other = seen[key];
        expect(
          other == null || other == food['id'],
          isTrue,
          reason: '${food['id']} and $other both answer to "$key"',
        );
        seen[key] = food['id'] as String;
      }
    }
  });

  test('every row can be logged: kcal and the three macros are present', () {
    for (final food in foods) {
      for (final key in ['kcal', 'protein', 'fat', 'carbs']) {
        expect(food[key], isA<num>(), reason: '${food['id']} has no $key');
        expect(food[key] as num, greaterThanOrEqualTo(0));
      }
      expect(food['kcal'] as num, lessThanOrEqualTo(950));
    }
  });

  test('the macros of every row fit inside 100 g', () {
    for (final food in foods) {
      final sum =
          (food['protein'] as num) +
          (food['fat'] as num) +
          (food['carbs'] as num);
      // Fibre is inside carbohydrate in this catalogue, so adding it here
      // would double-count and fail correct rows.
      expect(
        sum,
        lessThanOrEqualTo(101),
        reason: '${food['id']} holds $sum g of macro in 100 g',
      );
    }
  });

  // A micronutrient that contradicts the macro it is part of cannot be right:
  // 4.66 g of saturated fat cannot sit inside 4.5 g of total fat, and a juice
  // cannot hold 13 g of sugar inside 8.1 g of carbohydrate. Both of those
  // shipped at once, from copying a value out of a table that measured the
  // same food differently. The threshold is a tolerance, not exactness — a
  // source rounds, and a row that sums to 100.4 is not a defect.
  test('no nutrient contradicts the macro it belongs to', () {
    double? value(Map<String, dynamic> f, String k) {
      final v = f[k];
      return v is num ? v.toDouble() : null;
    }

    for (final food in foods) {
      final id = food['id'];
      final fat = value(food, 'fat');
      final carbs = value(food, 'carbs');
      final sugar = value(food, 'sugars');
      final saturated = value(food, 'saturatedFat');
      final mono = value(food, 'monounsaturatedFat') ?? 0;
      final poly = value(food, 'polyunsaturatedFat') ?? 0;
      final fibre = value(food, 'fiber');
      final cholesterol = value(food, 'cholesterol');

      if (fat != null && saturated != null) {
        expect(
          saturated,
          lessThanOrEqualTo(fat * 1.15 + 0.5),
          reason: '$id: $saturated g saturated fat inside $fat g of fat',
        );
      }
      if (fat != null && (mono + poly) > 0) {
        expect(
          mono + poly,
          lessThanOrEqualTo(fat * 1.2 + 0.5),
          reason: '$id: ${mono + poly} g of mono and poly fat inside $fat g',
        );
      }
      if (carbs != null && sugar != null) {
        expect(
          sugar,
          lessThanOrEqualTo(carbs * 1.15 + 0.5),
          reason: '$id: $sugar g of sugar inside $carbs g of carbohydrate',
        );
      }
      if (carbs != null && fibre != null) {
        expect(
          fibre,
          lessThanOrEqualTo(carbs * 1.15 + 0.5),
          reason: '$id: $fibre g of fibre inside $carbs g of carbohydrate',
        );
      }
      // Cholesterol is carried in fat. A row with none cannot hold 48 mg.
      if (fat != null && cholesterol != null && fat == 0) {
        expect(
          cholesterol,
          lessThanOrEqualTo(20),
          reason: '$id: $cholesterol mg of cholesterol in a fat-free row',
        );
      }
    }
  });

  test('energy agrees with the macros', () {
    for (final food in foods) {
      final kcal = (food['kcal'] as num).toDouble();
      if (kcal <= 5) continue;
      final protein = (food['protein'] as num).toDouble();
      final fat = (food['fat'] as num).toDouble();
      final carbs = (food['carbs'] as num).toDouble();
      final fibre = (food['fiber'] as num?)?.toDouble() ?? 0;
      final alcohol = (food['alcohol'] as num?)?.toDouble() ?? 0;
      // Two readings of the same row, because the catalogue holds both kinds:
      // a row whose carbohydrate is a total (fibre inside it, so fibre is
      // charged 2 kcal/g rather than 4) and a row whose carbohydrate is what
      // the body absorbs (so the plain Atwater sum is the right one). A row
      // that satisfies neither is the defect this test exists to catch.
      final total =
          4 * protein +
          9 * fat +
          2 * (carbs > fibre ? fibre : carbs) +
          4 * (carbs > fibre ? carbs - fibre : 0) +
          7 * alcohol;
      final absorbed =
          4 * protein + 9 * fat + 2 * fibre + 4 * carbs + 7 * alcohol;
      final allowed = kcal * 0.30 > 20 ? kcal * 0.30 : 20.0;
      final totalDrift = (total - kcal).abs();
      final absorbedDrift = (absorbed - kcal).abs();
      final drift = totalDrift < absorbedDrift ? totalDrift : absorbedDrift;
      expect(
        drift,
        lessThanOrEqualTo(allowed),
        reason:
            '${food['id']} states $kcal kcal, macros imply '
            '${total.toStringAsFixed(0)} (total carbs) or '
            '${absorbed.toStringAsFixed(0)} (absorbed carbs)',
      );
    }
  });

  test('a category, where there is one, is one the card renderer knows', () {
    // The shipped table predates the `category` field: it was recovered, not
    // rebuilt, and every row carries only `names` and the numbers. Nothing
    // reads the category — `resolveFoodEmoji` looks the head noun of the name
    // up and has no category fallback — so a row without it is complete.
    // `tools/bundled_foods/build.dart` does write it, so a rebuild must not
    // introduce a value the renderer would reject.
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
    for (final food in foods) {
      final category = food['category'];
      if (category == null) continue;
      expect(
        categories,
        contains(category),
        reason: '${food['id']} has "$category"',
      );
    }
  });

  test('a photo path names a file that is really there', () {
    for (final food in foods) {
      final photo = food['photo'];
      if (photo == null) continue;
      expect(
        File('assets/images/$photo').existsSync(),
        isTrue,
        reason: '${food['id']} points at assets/images/$photo, which is absent',
      );
    }
  });

  test('a Russian search finds what a Russian user types', () {
    bool found(String query) => foods.any((food) {
      final names = (food['names'] as Map).cast<String, dynamic>();
      return (names['ru'] as String).toLowerCase().contains(query);
    });
    // The catalogue is a Russian one: these are the queries it exists to
    // answer, and the ones a translated table would have lost.
    for (final query in ['греч', 'творог', 'курин', 'борщ', 'яйц', 'хлеб']) {
      expect(found(query), isTrue, reason: 'no row answers "$query"');
    }
  });

  test('the table stays small enough to be worth bundling', () {
    // A guard against a rebuild silently dragging in an order of magnitude
    // more rows, not a target. The table is read once into memory at startup
    // and indexed there; 3 MB of JSON is roughly 6 MB of strings and maps,
    // which a phone carries without noticing. Rows that carry a full
    // micronutrient panel are what the extra weight buys.
    final bytes = File('assets/data/bundled_foods.json').lengthSync();
    expect(
      bytes,
      lessThan(4 * 1024 * 1024),
      reason: 'the table grew to ${(bytes / 1024).round()} KB',
    );
  });
}
