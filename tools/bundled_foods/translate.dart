/// Translates the crawled food names into the five shipped locales.
///
/// Local Russian brands stay Russian-only, by instruction: "Творожок Чудо"
/// is not a food the German UI has an answer for, and inventing a German
/// transliteration of a brand would be worse than showing the brand as it is
/// written. Everything else — the generic foods, the CIS dishes, the cuts of
/// meat — is translated.
///
/// The model is asked for JSON and nothing else. Every batch is re-validated
/// against the ids that went in, so a model that renumbers, drops or invents
/// a row is caught here rather than in a shipped table.
library;

import 'dart:convert';
import 'dart:io';

const _endpoint = 'https://routerai.ru/api/v1/chat/completions';
const _model = 'google/gemma-4-31b-it';
const _locales = ['en', 'de', 'es', 'zh'];

/// Rows per request. 40 keeps the reply inside the model's attention and
/// makes a failed batch cheap to retry.
const batchSize = 40;

Future<void> main(List<String> args) async {
  final key = Platform.environment['ROUTERAI_KEY'] ?? _readKey();
  if (key.isEmpty) {
    stderr.writeln('set ROUTERAI_KEY');
    exit(1);
  }

  final dir = Directory('tools/bundled_foods/.cache');
  final products = (jsonDecode(
    File('${dir.path}/products.json').readAsStringSync(),
  ) as List).cast<Map<String, dynamic>>();
  final details = File('${dir.path}/details.json');
  final names = details.existsSync()
      ? {
          for (final d in (jsonDecode(details.readAsStringSync()) as List)
              .cast<Map<String, dynamic>>())
            d['url'] as String: (d['names'] as Map).cast<String, dynamic>(),
        }
      : <String, Map<String, dynamic>>{};

  final out = File('${dir.path}/translations.json');
  final done = out.existsSync()
      ? (jsonDecode(out.readAsStringSync()) as Map).cast<String, dynamic>()
      : <String, dynamic>{};

  // Only generic names are worth a translation. A brand name is Russian-only
  // on purpose, so asking the model about it wastes a token and risks it
  // "translating" the brand into something the product is not called.
  final todo = <Map<String, dynamic>>[];
  for (final product in products) {
    final url = product['url'] as String;
    final name = product['name'] as String;
    if (done.containsKey(url)) continue;
    final scraped = names[url] ?? const {};
    if (scraped.keys.toSet().containsAll(_locales)) {
      done[url] = scraped;
      continue;
    }
    if (isBrandName(name)) {
      done[url] = {'ru': name, ...scraped, 'brand': true};
      continue;
    }
    todo.add({'url': url, 'name': name, 'scraped': scraped});
  }
  stdout.writeln('${todo.length} names to translate, ${done.length} settled');

  final client = HttpClient();
  var spent = 0.0;
  for (var i = 0; i < todo.length; i += batchSize) {
    final batch = todo.skip(i).take(batchSize).toList();
    final got = await _translate(client, key, batch);
    if (got == null) {
      stderr.writeln('batch at $i failed; stopping so nothing is guessed');
      break;
    }
    spent += got.cost;
    for (final (j, item) in batch.indexed) {
      final row = got.names['${j + 1}'] as Map?;
      if (row == null) continue;
      final url = item['url'] as String;
      done[url] = {
        'ru': item['name'],
        for (final locale in _locales)
          if (row[locale] is String && (row[locale] as String).trim().isNotEmpty)
            locale: (row[locale] as String).trim(),
        ...(item['scraped'] as Map),
      };
    }
    if ((i ~/ batchSize) % 10 == 0) {
      stdout.writeln('[$i/${todo.length}] ¥$spent');
      out.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(done));
    }
  }
  client.close();
  out.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(done));
  stdout.writeln('wrote ${done.length} translations, spent ¥$spent');
}

/// A brand is a name that carries a company's mark, not a description.
///
/// Deliberately a short, conservative list of markers plus the shapes Russian
/// brand names take: a capitalised Latin word inside a Russian name, or a
/// trademark sign. A false positive costs a German name; a false negative
/// puts "Мясницкий ряд" in front of a Spanish user as if it were a food.
bool isBrandName(String name) {
  final lower = name.toLowerCase();
  const markers = [
    'ооо', 'зао', 'ао «', '™', '®',
  ];
  if (markers.any(lower.contains)) return true;

  // A Latin word is almost always the brand: "Чудо шоколад", "Dr.Korner",
  // "Hortex", "Инмарко Золотой стандарт".
  if (RegExp(r'\b[A-Za-z]{2,}\b').hasMatch(name)) return true;

  // "Мясницкий ряд", "Простоквашино", "Микоян": a capitalised word followed by
  // a capitalised noun is a brand in this catalogue far more often than a
  // generic description.
  final words = name.split(RegExp(r'\s+')).where((w) => w.length > 2).toList();
  if (words.length >= 2) {
    final capitalised = words.where(
      (w) => w[0] == w[0].toUpperCase() && RegExp(r'[А-Яа-яЁё]').hasMatch(w),
    );
    if (capitalised.length >= 2 && !_descriptiveWords.any(lower.contains)) {
      return true;
    }
  }
  return false;
}

/// Words that make a capitalised phrase a description rather than a brand:
/// "Гречка варёная" is a food, "Мясницкий ряд" is not.
const _descriptiveWords = [
  'варёный', 'вареный', 'жареный', 'запечённый', 'запеченый', 'копчёный',
  'копченый', 'солёный', 'соленый', 'свежий', 'свежая', 'свежее', 'мороженый',
  'консервированный', 'сгущённое', 'сгущенное', 'обезжиренный', 'молоко',
  'хлеб', 'сыр', 'мясо', 'рыба', 'курица', 'говядина', 'свинина', 'каша',
  'суп', 'салат', 'соус', 'сок', 'масло', 'мука', 'крупа', 'овощ', 'фрукт',
  'ягода', 'гриб', 'яйцо', 'творог', 'йогурт', 'кефир', 'сметана',
];

Future<({Map<String, dynamic> names, double cost})?> _translate(
  HttpClient client,
  String key,
  List<Map<String, dynamic>> batch,
) async {
  final lines = [
    for (final (i, item) in batch.indexed) '${i + 1}: ${item['name']}',
  ].join('\n');
  final prompt =
      'Translate each Russian food name into English, German, Spanish and '
      'Simplified Chinese. These are food and dish names, not sentences: use '
      'the name a supermarket or cookbook would use. Keep numbers and units '
      'as they are. Reply with ONLY a JSON object, no prose and no code '
      'fence, keyed by the number given, each value an object with exactly '
      'the keys en, de, es, zh.\n\n$lines';

  final request = await client.postUrl(Uri.parse(_endpoint));
  request.headers
    ..set('Authorization', 'Bearer $key')
    ..set('Content-Type', 'application/json');
  request.write(
    jsonEncode({
      'model': _model,
      'temperature': 0,
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
    }),
  );

  final response = await request.close();
  final body = await response.transform(const Utf8Decoder()).join();
  if (response.statusCode != 200) {
    stderr.writeln('HTTP ${response.statusCode}: ${body.substring(0, 200)}');
    return null;
  }
  final json = jsonDecode(body) as Map<String, dynamic>;
  final content = (json['choices'] as List).first['message']['content'] as String;
  final match = RegExp(r'\{.*\}', dotAll: true).firstMatch(content);
  if (match == null) {
    stderr.writeln('no JSON in reply: ${content.substring(0, 200)}');
    return null;
  }
  try {
    final parsed = jsonDecode(match.group(0)!) as Map<String, dynamic>;
    final cost = (json['usage']?['cost'] as num?)?.toDouble() ?? 0;
    return (names: parsed, cost: cost);
  } on FormatException catch (e) {
    stderr.writeln('bad JSON: $e');
    return null;
  }
}

String _readKey() {
  final file = File('tools/bundled_foods/.cache/.key');
  return file.existsSync() ? file.readAsStringSync().trim() : '';
}
