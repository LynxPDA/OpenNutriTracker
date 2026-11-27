/// How a food is recognised as "the same food" across the places it can be
/// stored: the custom-meal library, a diary snapshot, a search result.
///
/// **The barcode, or failing that the name.** A barcode identifies a product
/// absolutely — two brands may both be called "Молоко" and must stay apart.
/// A name identifies what a person typed: some foods have no barcode at all,
/// and those are precisely the ones the user created themselves.
///
/// [mealIdentity] is what the library and the diary agree on. [mealDraftKey]
/// is the weaker form used where several records of one barcode-less food can
/// pile up: it folds case, whitespace and `ё → е`, because "Колбаса копчёная"
/// typed in March and "колбаса копченая" typed in June are one food to the
/// person who typed them, and were two cards in Recent.
///
/// A *generated* id is never an identity. Quick Add stamps a fresh UUID into
/// `meal.code` for every entry (`IdGenerator.getUniqueID`), and deduplicating
/// on `code ?? name` made five "Шаурма" quick adds five separate rows.
/// [isGeneratedId] is how that is recognised: a UUID is not a barcode, and
/// nothing a user typed looks like one.
library;

import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// The identity a library entry and a diary entry share: the barcode, else the
/// name exactly as stored.
///
/// Kept verbatim — including case — because this is the key the library
/// replaces by (`CustomMealDataSource.saveCustomMeal`) and the key a diary
/// remap moves entries to. Folding here would silently merge two library
/// entries a user deliberately created with different capitalisation.
String? mealIdentity(String? code, String? name) {
  final realCode = _realCode(code);
  if (realCode != null) return realCode;
  final trimmed = name?.trim();
  // A blank name is no identity at all. Returning it as-is would make every
  // nameless meal share the key "" and collapse into one another.
  return (trimmed == null || trimmed.isEmpty) ? null : name;
}

/// The looser key used where several snapshots of one food are collapsed:
/// barcodes stay exact, and everything else folds to a comparable form.
///
/// Returns null when the meal can be identified by neither, which the callers
/// read as "do not collapse this one".
String? mealDraftKey({String? code, String? name}) {
  final barcode = _realCode(code);
  if (barcode != null) return 'barcode:$barcode';
  final folded = foldFoodName(name);
  if (folded.isEmpty) return null;
  return 'name:$folded';
}

/// [name] reduced to what two spellings of one food share: no surrounding
/// space, lower case, `ё` folded to `е`, and runs of whitespace collapsed.
///
/// `ё` is the one Cyrillic letter people write both ways — "копчёная" and
/// "копченая" are the same word — and it is folded rather than ignored so
/// that one spelling does not have to be typed to find the other.
///
/// Deeper normalisation (case endings, transliteration) is deliberately not
/// here: this function decides *identity*, where a false merge overwrites
/// somebody's numbers. Matching by inflection belongs in the search matcher,
/// where a wrong match only affects the order of a list.
String foldFoodName(String? name) {
  if (name == null) return '';
  return name
      .replaceAll('ё', 'е')
      .replaceAll('Ё', 'Е')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

/// A UUID in its canonical 8-4-4-4-12 form, the shape [IdGenerator] produces.
final RegExp _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// True when [code] is an id this app generated rather than a barcode someone
/// scanned or typed.
///
/// Generated ids are what made Quick Add fragment: they are stored in the same
/// field as a barcode, so everything that keyed on `code` treated each entry of
/// one food as a different product. A real barcode is 8–14 digits
/// (`isBarcodeFormatValid`) and can never match this.
bool isGeneratedId(String? code) => code != null && _uuid.hasMatch(code);

/// [code] when it is a real product barcode, else null.
String? _realCode(String? code) {
  if (code == null) return null;
  return isGeneratedId(code) ? null : code;
}

/// [meal]'s library identity — see [mealIdentity].
String? mealIdentityOf(MealEntity meal) => mealIdentity(meal.code, meal.name);

/// [meal]'s draft identity — see [mealDraftKey].
String? mealDraftKeyOf(MealEntity meal) =>
    mealDraftKey(code: meal.code, name: meal.name);

/// [meal]'s library identity, for a stored [MealDBO].
String? mealIdentityOfDBO(MealDBO meal) =>
    mealIdentity(meal.code, meal.name);
