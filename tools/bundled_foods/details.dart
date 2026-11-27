/// Adds what the category listing does not carry: micronutrients, serving
/// hints and any translation table the product page supplies.
///
/// The listing has kcal/protein/fat/carbs for 6773 foods in 33 requests, which
/// is why it is worth crawling at all. The product page is one request per
/// food, so this step is the expensive one and is cached per URL: a rerun after
/// a failed translation pass must not re-crawl 6773 pages.
library;

import 'dart:convert';
import 'dart:io';

const ua =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0 Safari/537.36';

/// Vitamins and minerals the source pages report, mapped to the nutrient keys
/// the app knows. Anything not in this map is dropped rather than guessed: a
/// mistranslated micronutrient is a wrong number on a health screen.
const _nutrientKeys = {
  // Vitamins.
  'b1': 'vitaminB1',
  'b2': 'vitaminB2',
  'b3': 'vitaminB3',
  'b4': 'choline',
  'b5': 'pantothenicAcid',
  'b6': 'vitaminB6',
  'b7': 'biotin',
  'b9': 'folate',
  'b12': 'vitaminB12',
  'c': 'vitaminC',
  'd': 'vitaminD',
  'e': 'vitaminE',
  'k': 'vitaminK',
  // Minerals.
  'ca': 'calcium',
  'fe': 'iron',
  'k+': 'potassium',
  'mg': 'magnesium',
  'mn': 'manganese',
  'cu': 'copper',
  'p': 'phosphorus',
  'na': 'sodium',
  's': 'sulfur',
  'zn': 'zinc',
  'se': 'selenium',
};

/// Languages the source's translation table uses, mapped to our locales.
const _languageKeys = {
  'английский': 'en',
  'немецкий': 'de',
  'испанский': 'es',
  'китайский (мандарин)': 'zh',
  'китайский': 'zh',
};

Future<void> main(List<String> args) async {
  final dir = Directory('tools/bundled_foods/.cache');
  final productsFile = File('${dir.path}/products.json');
  if (!productsFile.existsSync()) {
    stderr.writeln('run crawl.dart first');
    exit(1);
  }
  final products =
      (jsonDecode(await productsFile.readAsString()) as List)
          .cast<Map<String, dynamic>>();

  final details = File('${dir.path}/details.json');
  final cached = details.existsSync()
      ? {
          for (final d in (jsonDecode(await details.readAsString()) as List)
              .cast<Map<String, dynamic>>())
            d['url'] as String: d,
        }
      : <String, Map<String, dynamic>>{};

  final client = HttpClient();
  var done = 0;
  for (final product in products) {
    final url = product['url'] as String;
    done++;
    if (cached.containsKey(url)) continue;
    final html = await _get(client, url);
    if (html == null) continue;
    cached[url] = _parseDetail(html, url);
    if (done % 100 == 0) {
      stdout.writeln('[$done/${products.length}] ${cached.length} fetched');
      // Write as we go: a crawl that dies at 5000 pages should not lose them.
      await _write(details, cached.values);
    }
  }
  client.close();
  await _write(details, cached.values);
  stdout.writeln(
    'wrote ${cached.length} details '
    '(${cached.values.where((d) => (d['nutrients'] as Map).isNotEmpty).length} '
    'with micronutrients)',
  );
}

Future<void> _write(File file, Iterable<Map<String, dynamic>> rows) =>
    file.writeAsString(const JsonEncoder.withIndent(' ').convert(rows.toList()));

/// Micronutrients, and the name in other languages when the page has a table
/// of them.
///
/// The page has up to nine tables; they are classified by their header row
/// rather than by position, because not every product has every table and an
/// index would read the amino-acid table as vitamins on those that do not.
Map<String, dynamic> _parseDetail(String html, String url) {
  final nutrients = <String, double>{};
  final names = <String, String>{};

  var proteinGrams = 0.0;
  for (final table in RegExp(r'<table.*?</table>', dotAll: true)
      .allMatches(html)) {
    final rows = RegExp(r'<tr[^>]*>(.*?)</tr>', dotAll: true)
        .allMatches(table.group(0)!)
        .map(
          (r) => RegExp(r'<t[dh][^>]*>(.*?)</t[dh]>', dotAll: true)
              .allMatches(r.group(1)!)
              .map((c) => _text(c.group(1)!))
              .toList(),
        )
        .where((cells) => cells.isNotEmpty)
        .toList();
    if (rows.length < 2) continue;

    final header = rows.first.join(' ').toLowerCase();
    final body = rows.skip(1).toList();

    if (header.contains('язык')) {
      for (final cells in body) {
        if (cells.length < 2) continue;
        final locale = _languageKeys[cells[0].toLowerCase().trim()];
        if (locale == null) continue;
        // The writing cell can carry a parenthetical gloss; the name is the
        // first run of non-Latin-or-Latin characters before it.
        final name = cells[1].split('(').first.trim();
        if (name.isNotEmpty) names.putIfAbsent(locale, () => name);
      }
      continue;
    }

    if (header.contains('витамин') || header.contains('микроэлемент')) {
      for (final cells in body) {
        if (cells.length < 2) continue;
        final key = _nutrientKeys[cells[0].toLowerCase().trim()];
        if (key == null) continue;
        final amount = _num(cells[1]);
        if (amount != null) nutrients.putIfAbsent(key, () => amount);
      }
      continue;
    }

    // "Белки | Незаменимые аминокислоты | 0,221" carries the total on the
    // header row of the amino-acid table, in the third cell of row zero.
    if (header.contains('аминокислот')) {
      final total = _num(rows.first.length > 2 ? rows.first[2] : '');
      if (total != null) proteinGrams = total;
    }
  }

  return {
    'url': url,
    'nutrients': nutrients,
    'names': names,
    if (proteinGrams > 0) 'aminoProtein': proteinGrams,
  };
}

String _text(String html) => html
    .replaceAll(RegExp(r'<[^>]+>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

double? _num(String s) {
  final m = RegExp(r'-?\d+(?:[.,]\d+)?').firstMatch(s.replaceAll(' ', ''));
  if (m == null) return null;
  return double.tryParse(m.group(0)!.replaceAll(',', '.'));
}

Future<String?> _get(HttpClient client, String url) async {
  try {
    final request = await client.getUrl(Uri.parse(url));
    request.headers.set('User-Agent', ua);
    final response = await request.close();
    if (response.statusCode != 200) return null;
    final body = await response
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    return body;
  } catch (e) {
    stderr.writeln('$url: $e');
    return null;
  }
}
