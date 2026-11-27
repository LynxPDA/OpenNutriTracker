/// Whether a food the app already holds answers what the user typed.
///
/// One matcher for every place a local food list is filtered: the search
/// results, the Recent tab, the Favourites tab. They used to differ, and the
/// difference was the bug — Search folded `ё → е` and allowed a Russian case
/// ending, while Recent and Favourites did a bare `contains`. So "Колбаса
/// копчёная" was found by "колбаса копченая" in Search and *not* in the two
/// tabs that show the user's own food, which is the only tier of results the
/// app controls completely.
///
/// The rules below are tuned for food names, not general text. They are
/// deliberately loose: a wrong match only reorders a list the user is
/// already looking at, and missing one of the user's own foods is worse than
/// showing a near neighbour above it. Identity is the opposite question, and
/// it lives in `meal_identity.dart` with stricter rules.
library;

/// Splits on anything that is not a letter or a digit, so "колбаса,"
/// answers "колбаса" and "2%" stays one word.
final RegExp _wordSeparator = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// [word] with `ё` folded to `е`.
///
/// Russian food names are written both ways — "копчёная" and "копченая" are
/// the same word — and people type whichever their keyboard offers. Neither
/// spelling may be required for the other to match. Only these two letters:
/// folding further would start treating distinct words as one.
String foldYo(String word) =>
    word.contains('ё') ? word.replaceAll('ё', 'е') : word;

/// Whether [meal] answers [query], a search string the caller has already
/// lower-cased.
///
/// A whole-phrase hit short-circuits. Failing that, the query is split into
/// words and the name must answer *most* of them — see [mealNameAnswersQuery]
/// for why not all.
bool mealMatchesQuery({
  required String? name,
  required String? brands,
  required String query,
}) {
  final lowerName = name?.toLowerCase();
  final lowerBrands = brands?.toLowerCase();
  if ((lowerName?.contains(query) ?? false) ||
      (lowerBrands?.contains(query) ?? false)) {
    return true;
  }

  final queryWords = <String>[
    for (final word in query.split(_wordSeparator))
      if (word.length > 1) foldYo(word),
  ];
  if (queryWords.isEmpty) return false;

  // A brand answers on its own. `Lindt` finds "Dark Chocolate" branded
  // Lindt even though neither name word appears in the query: the brand is
  // what the user typed and how the product is sold, so it is a complete
  // answer rather than a share of one. Name words are scored instead —
  // most of them, not all — because a name is a thing and the query is a
  // phrase that may name it in passing.
  final brandWords = <String>[
    for (final word in lowerBrands?.split(_wordSeparator) ?? const <String>[])
      if (word.length > 1) foldYo(word),
  ];
  if (brandWords.any(
    (word) => queryWords.any((q) => wordAnswers(q, word)),
  )) {
    return true;
  }

  return mealNameAnswersQuery(lowerName, queryWords);
}

/// Whether the name [lowerName] answers enough of [queryWords].
///
/// **Every word is not required.** The obvious rule — all query words must
/// answer — was tried first and is wrong at exactly the length a meal line
/// produces. `нарезка копченой колбасы с фокаччей` names a food in the box
/// twice over and still shares no whole word with `Колбаса копчёная`; a
/// conjunction or a container word is enough to fail it. Requiring every
/// word makes a longer query find *less*, which is the opposite of what a
/// user typing more of what they want expects.
bool mealNameAnswersQuery(String? lowerName, List<String> queryWords) {
  final foodWords = <String>[
    for (final word in lowerName?.split(_wordSeparator) ?? const <String>[])
      if (word.length > 1) foldYo(word),
  ];
  if (foodWords.isEmpty) return false;

  final answered = foodWords
      .where((word) => queryWords.any((q) => wordAnswers(q, word)))
      .length;
  // Most of the name, and never none of it. `~(foodWords.length ~/ 2)`
  // rounds a two-word name up to two — both must answer — and a four-word
  // name down to two.
  //
  // The name side alone cannot tell "one word of a two-word name" from "a
  // name that answers one of two typed words": "колбаса" is a declension of
  // "Колбаса копчёная" and must find it, while "колбаса сыр" is a request for
  // something cheese-flavoured that the name does not answer. What separates
  // them is the query, not the name: a one-word query is a word to look for,
  // a multi-word one is a phrase whose words all have to land. So the loose
  // reading is allowed only for a single typed word.
  // A typed phrase is a set of constraints, and a row that answers only one
  // of two typed words is not what was asked for. The meal-line case is
  // longer than that and still has to land: "нарезка копченой колбасы с
  // фокаччей" shares no whole word with "Колбаса копчёная" and must find it,
  // so the loose reading stays for phrases long enough to carry a
  // conjunction, a container or a preparation.
  if (queryWords.length == 1) return answered >= 1;
  if (queryWords.length == 2) return answered == foodWords.length;
  return answered >= foodWords.length - (foodWords.length ~/ 2);
}

/// Whether [word] answers [queryWord], allowing an ending on either one.
///
/// Both directions are tried because both readings occur in an ordinary
/// query: a name in the box may be singular where the phrase is plural
/// ("яйцо" for "яиц"), and the reverse happens when the user types a
/// declension the name does not have.
bool wordAnswers(String queryWord, String word) {
  if (word == queryWord) return true;
  for (final stem in _stems(queryWord)) {
    if (word.startsWith(stem)) return true;
  }
  for (final stem in _stems(word)) {
    if (queryWord.startsWith(stem)) return true;
  }
  return false;
}

/// [word] and [word] with one and two trailing letters removed.
///
/// A case ending in Russian is one letter far more often than two, but
/// "яблоки" → "яблок" needs one and "помидоров" → "помидор" two, so both
/// are offered and either may answer. Never shorter than four letters, or
/// "сыр" would become "сы" and "сырок" would answer "сырьё".
Iterable<String> _stems(String word) sync* {
  if (word.length > 5) yield word.substring(0, word.length - 1);
  if (word.length > 6) yield word.substring(0, word.length - 2);
}

/// [query] lower-cased and trimmed, the form the matcher expects.
String normalizeQuery(String query) => query.trim().toLowerCase();
