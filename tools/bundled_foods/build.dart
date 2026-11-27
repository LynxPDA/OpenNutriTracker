/// Builds `assets/data/bundled_foods.json` and the photo set from the crawl.
///
/// Inputs (all under `.cache/`, all produced by the other steps):
///   products.json     — 6773 rows from 33 category pages, with macros
///   details.json      — per-product micronutrients and any name translations
///   translations.json — the model's translations of the generic names
///   images/           — the 512×512 photos, downloaded once
///
/// The output is **committed**: a build must never need the network, and a
/// user's offline search must not depend on a download that happened on the
/// maintainer's machine.
library;

import 'dart:convert';
import 'dart:io';

import 'checks.dart';

const locales = ['en', 'ru', 'de', 'es', 'zh'];

/// Photos are 192 px at WebP quality 80: ~2.2 KB each, sharp on the 56 dp
/// thumbnail the card actually draws (56 dp × 3 = 168 px on a dense screen),
/// and small enough that 2000 of them cost ~4.5 MB rather than the 140 MB the
/// 512 px JPEGs would.
const imageSize = 192;
const imageQuality = 80;

/// Categories whose rows are dishes, breads and brands rather than raw food.
const _categoryMap = {
  'raw': 'other',
  'sea': 'other',
  'vegetable': 'vegetables',
  'fruit': 'fruit',
  'berry': 'fruit',
  'nut': 'nuts',
  'mushroom': 'vegetables',
  'egg': 'eggs',
  'milk': 'dairy',
  'cheese': 'dairy',
  'butter': 'oils',
  'beef': 'meat',
  'sausage': 'meat',
  'sport': 'other',
  'cereals': 'grains',
  'bread': 'bakery',
  'cake': 'sweets',
  'chocolate': 'sweets',
  'icecream': 'sweets',
  'snack': 'sweets',
  'juice': 'drinks',
  'drink': 'drinks',
  'alcohol': 'drinks',
  'soup': 'dishes',
  'salad': 'dishes',
  'meal': 'dishes',
  'tort': 'dishes',
  'japan': 'dishes',
  'mcdonalds': 'dishes',
  'kfc': 'dishes',
  'burger-king': 'dishes',
  'baby': 'other',
  'choice': 'other',
};

Future<void> main(List<String> args) async {
  final cache = Directory('tools/bundled_foods/.cache');
  final products =
      (jsonDecode(File('${cache.path}/products.json').readAsStringSync())
              as List)
          .cast<Map<String, dynamic>>();
  final details = _byUrl('${cache.path}/details.json');
  final translations = (jsonDecode(
    File('${cache.path}/translations.json').readAsStringSync(),
  ) as Map).cast<String, dynamic>();

  final foods = <Map<String, dynamic>>[];
  final usedNames = <String, String>{};
  final seenIds = <String>{};

  for (final product in products) {
    final url = product['url'] as String;
    final ru = (product['name'] as String).trim();
    if (ru.isEmpty) continue;

    final translation = (translations[url] as Map?)?.cast<String, dynamic>();
    if (translation == null) continue;

    final kcal = (product['kcal'] as num).toDouble();
    final protein = (product['protein'] as num).toDouble();
    final fat = (product['fat'] as num).toDouble();
    final carbs = (product['carbs'] as num).toDouble();

    // A row that fails the energy check is a typo in the source, and shipping
    // it puts a wrong number in front of someone counting calories.
    if (kcal > 5 &&
        !atwaterHolds(
          kcal: kcal,
          protein: protein,
          fat: fat,
          carbs: carbs,
        )) {
      continue;
    }
    if (!macrosFit(protein, fat, carbs)) continue;

    final id = _slug(ru);
    if (id.isEmpty || id.length > 60 || !seenIds.add(id)) continue;

    // A local brand keeps its Russian name in every locale, by instruction:
    // "Активиа" is not called anything else, and a transliteration would be a
    // word no German user could search for.
    final branded = translation['brand'] == true;
    final names = <String, String>{'ru': ru};
    for (final locale in locales) {
      if (locale == 'ru') continue;
      final translated = translation[locale];
      if (!branded &&
          translated is String &&
          translated.trim().isNotEmpty) {
        names[locale] = translated.trim();
      }
    }

    // Two foods with the same name in one language make each other unfindable.
    final clash = names.entries.any(
      (e) => usedNames.containsKey('${e.key}:${normaliseName(e.value)}'),
    );
    if (clash) continue;
    for (final e in names.entries) {
      usedNames['${e.key}:${normaliseName(e.value)}'] = id;
    }

    final detail = details[url];
    final nutrients =
        (detail?['nutrients'] as Map?)?.cast<String, dynamic>() ?? const {};

    foods.add({
      'id': 'builtin:$id',
      'category': _categoryMap[product['category']] ?? 'other',
      'unit': 'g',
      'names': names,
      // A brand with no translation is still findable in Russian, which is
      // where it is sold; the alternative was dropping it.
      if (!branded) 'translated': true,
      'kcal': kcal,
      'protein': protein,
      'fat': fat,
      'carbs': carbs,
      for (final e in nutrients.entries)
        if (e.value is num && (e.value as num) >= 0) e.key: e.value,
      if (product['image'] != null) 'photo': 'bundled/${_slug(ru)}.webp',
    });
  }

  final out = File('assets/data/bundled_foods.json');
  await out.parent.create(recursive: true);
  await out.writeAsString(
    const JsonEncoder.withIndent(' ').convert({
      'version': _version(),
      'foods': foods,
    }),
    flush: true,
  );
  stdout.writeln('wrote ${foods.length} foods to ${out.path}');
  stdout.writeln(
    '${foods.where((f) => f.containsKey('photo')).length} with a photo, '
    '${foods.where((f) => f.containsKey('vitaminC')).length} with vitamin C',
  );
}

/// `YYYY-MM`, so the settings line can say which table the user has.
String _version() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}';
}

Map<String, Map<String, dynamic>> _byUrl(String path) {
  final file = File(path);
  if (!file.existsSync()) return {};
  return {
    for (final d in (jsonDecode(file.readAsStringSync()) as List)
        .cast<Map<String, dynamic>>())
      d['url'] as String: d,
  };
}

/// A stable ASCII id. A stored intake keeps it, so it never carries a locale
/// and never depends on the name being spelled the same way twice.
String _slug(String name) {
  const map = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'e',
    'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'y', 'к': 'k', 'л': 'l', 'м': 'm',
    'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u',
    'ф': 'f', 'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'shch',
    'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
  };
  final buffer = StringBuffer();
  for (final rune in name.toLowerCase().runes) {
    final c = String.fromCharCode(rune);
    if (RegExp(r'[a-z0-9]').hasMatch(c)) {
      buffer.write(c);
    } else if (map.containsKey(c)) {
      buffer.write(map[c]);
    } else {
      buffer.write('_');
    }
  }
  return buffer
      .toString()
      .replaceAll(RegExp('_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
}
