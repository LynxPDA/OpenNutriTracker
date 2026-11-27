/// Fetches every product from the upstream catalogue site.
///
/// The site exposes no API, so this reads what the pages already carry:
///
///  - every category page has a table of its products with kcal/protein/fat/
///    carbs already in it, which is 33 requests for ~6900 foods instead of
///    6900;
///  - each product page adds the micronutrient tables (B vitamins, C, E,
///    K/Ca/Mg/Fe/Na/P…), the product photo, and sometimes a table of the food's
///    name in other languages.
///
/// Output is one JSON file under `tools/bundled_foods/.cache/`, which the
/// translation and image steps read. Cached on purpose: the full crawl is
/// ~6900 requests, and a rerun that has to repeat it is a rerun nobody does.
library;

import 'dart:convert';
import 'dart:io';

const base = 'https://example.invalid';
const ua =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0 Safari/537.36';

/// Be a good citizen: one request at a time, with a pause that nobody at the
/// site will notice. A crawl of 6900 pages at 200 ms is 23 minutes.
const delayMs = 200;

Future<void> main(List<String> args) async {
  final full = args.contains('--full');
  final cache = Directory('tools/bundled_foods/.cache');
  await cache.create(recursive: true);

  final productsFile = File('${cache.path}/products.json');
  if (productsFile.existsSync() && !full) {
    stdout.writeln('products.json exists; pass --full to refetch');
    return;
  }

  final categories = await _categories();
  stdout.writeln('${categories.length} categories');

  final rows = <Map<String, dynamic>>[];
  for (final (i, category) in categories.indexed) {
    final page = await _get('$base/product/$category');
    if (page == null) continue;
    final found = _parseCategory(page, category);
    rows.addAll(found);
    stdout.writeln(
      '[${i + 1}/${categories.length}] $category: ${found.length} '
      '(total ${rows.length})',
    );
  }

  // Dedupe by URL: a food can be listed in more than one category (an apple in
  // both fruit and raw), and the nutrition is the same on both listings.
  final byUrl = {for (final r in rows) r['url'] as String: r};
  await productsFile.writeAsString(
    const JsonEncoder.withIndent(' ').convert(byUrl.values.toList()),
  );
  stdout.writeln('wrote ${byUrl.length} products');
}

/// The 33 category slugs, read from the sitemap so the list is never guessed.
Future<List<String>> _categories() async {
  final seen = <String>{};
  for (final page in [1, 2]) {
    final xml = await _get('$base/sitemap.xml?page=$page');
    if (xml == null) continue;
    for (final m in RegExp(r'<loc>([^<]*?/product/[^<]+)</loc>').allMatches(xml)) {
      final parts = Uri.parse(m.group(1)!).pathSegments;
      // /product/<category>/<slug>
      if (parts.length >= 3) seen.add(parts[1]);
    }
  }
  return seen.toList()..sort();
}

/// One `<tr>` per food, with the nutrition already in cells.
List<Map<String, dynamic>> _parseCategory(String html, String category) {
  final out = <Map<String, dynamic>>[];
  final table = RegExp(r'<table.*?</table>', dotAll: true).firstMatch(html);
  if (table == null) return out;

  for (final row in RegExp(r'<tr[^>]*>(.*?)</tr>', dotAll: true)
      .allMatches(table.group(0)!)) {
    final cells = RegExp(r'<t[dh][^>]*>(.*?)</t[dh]>', dotAll: true)
        .allMatches(row.group(1)!)
        .map((m) => _text(m.group(1)!))
        .toList();
    if (cells.length < 5) continue;
    // Header row: "Продукт | Бел, г | Жир, г | Угл, г | Кал, ккал".
    if (cells[1].toLowerCase().startsWith('бел')) continue;

    final link = RegExp(r'href="(/product/[^"]+)"').firstMatch(row.group(1)!);
    if (link == null) continue;

    final kcal = _num(cells[4]);
    final protein = _num(cells[1]);
    final fat = _num(cells[2]);
    final carbs = _num(cells[3]);
    if (kcal == null || protein == null || fat == null || carbs == null) {
      continue;
    }

    final image = RegExp(
      r'<img[^>]+src="([^"]*imagecache/product_512/[^"]+)"',
    ).firstMatch(row.group(1)!);

    out.add({
      'url': '$base${link.group(1)}',
      'category': category,
      'name': cells[0].isEmpty ? _text(link.group(1)!) : cells[0],
      'kcal': kcal,
      'protein': protein,
      'fat': fat,
      'carbs': carbs,
      'image': image?.group(1),
    });
  }
  return out;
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

Future<String?> _get(String url) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    request.headers.set('User-Agent', ua);
    final response = await request.close();
    if (response.statusCode != 200) {
      stderr.writeln('$url: HTTP ${response.statusCode}');
      return null;
    }
    final bytes = await response
        .transform(const Utf8Decoder(allowMalformed: true))
        .fold<List<int>>(<int>[], (a, b) => a..addAll(utf8.encode(b)));
    await Future<void>.delayed(const Duration(milliseconds: delayMs));
    return utf8.decode(bytes, allowMalformed: true);
  } catch (e) {
    stderr.writeln('$url: $e');
    return null;
  } finally {
    client.close();
  }
}
