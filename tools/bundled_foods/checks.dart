/// The rules a bundled food row has to satisfy, in one place.
///
/// `build.dart` uses them to drop a row before it is written, `validate.dart`
/// and the dataset test use them to fail the build if one slips through. They
/// must agree, so they are the same functions rather than copies of the same
/// arithmetic.
library;

/// Atwater coefficients, kcal per gram.
const kProtein = 4.0, kFat = 9.0, kCarbs = 4.0;

/// Energy the macros imply, in kcal per 100 g.
///
/// The plain sum, with no fibre or ethanol term. This is a **rule change, not
/// a bug fix**: the table used to carry fibre and alcohol columns, and the
/// check credited fibre at 2 kcal/g and ethanol at 7 so that a row with a
/// separate fibre figure and a glass of wine could both reconcile. Those
/// columns are gone. What is stored now is carbohydrate as the label prints
/// it, digested at 4, and a row whose stated energy needs a term this function
/// does not have is a row that should not ship.
double atwaterKcal({
  required double protein,
  required double fat,
  required double carbs,
}) {
  return protein * kProtein + fat * kFat + carbs * kCarbs;
}

/// How far the stated energy may sit from the energy its macros imply.
///
/// Measured against the shipped catalogue rather than assumed: see
/// `validate.dart`, which prints the rejection rate the threshold produces.
const atwaterTolerance = 0.30;

/// A floor, in kcal, so rounding on a low-energy food is not a failure. A
/// cucumber at 15 kcal cannot be checked to the kilocalorie by macros given to
/// one decimal, and 4 kcal is not a typo.
const atwaterFloorKcal = 20.0;

/// True when the stated [kcal] and the macros describe the same food.
bool atwaterHolds({
  required double kcal,
  required double protein,
  required double fat,
  required double carbs,
}) {
  final implied = atwaterKcal(
    protein: protein,
    fat: fat,
    carbs: carbs,
  );
  final drift = (implied - kcal).abs();
  final relative = kcal * atwaterTolerance;
  return drift <= (relative > atwaterFloorKcal ? relative : atwaterFloorKcal);
}

/// The most a food's macros can weigh, per 100 g.
///
/// Nothing is added on top of carbohydrate any more, but the ceiling stays:
/// a rebuild that reintroduces a separate "of which" figure has to notice it
/// is pushing the row past the weight of the food it describes.
const maxMacroBulk = 101.0;

/// True when protein, fat and carbohydrate still fit inside the food.
bool macrosFit(double protein, double fat, double carbs) =>
    protein + fat + carbs <= maxMacroBulk;

/// Folds a name to the form two rows have to differ in.
///
/// `ё` → `е` because a Russian user types either; case and punctuation because
/// "Гречка варёная" and "гречка вареная" are one food.
String normaliseName(String name) {
  final buffer = StringBuffer();
  for (final rune in name.toLowerCase().runes) {
    final c = String.fromCharCode(rune);
    if (c == 'ё') {
      buffer.write('е');
    } else if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(c)) {
      buffer.write(c);
    }
  }
  return buffer.toString();
}
