/// The rules a bundled food row has to satisfy, in one place.
///
/// `build.dart` uses them to drop a row before it is written, `validate.dart`
/// and the dataset test use them to fail the build if one slips through. They
/// must agree, so they are the same functions rather than copies of the same
/// arithmetic.
library;

/// Atwater coefficients, kcal per gram.
const kProtein = 4.0, kFat = 9.0, kCarbs = 4.0, kFibre = 2.0, kAlcohol = 7.0;

/// Energy the macros imply, in kcal per 100 g.
///
/// Fibre is subtracted from carbohydrate before it is charged 4 kcal/g, and
/// added back at 2: a table that reports carbohydrate "by difference" has
/// already counted the fibre inside it, and charging all of it at 4
/// double-counts. When the source does not report fibre the term is simply
/// zero, which is the plain Atwater sum.
///
/// [alcohol] is ethanol in grams per 100 g, charged at its own 7 kcal/g. A
/// drink that reports 33 g of ethanol and no carbohydrate is still 235 kcal,
/// and without this term every wine and spirit in a catalogue fails the
/// energy check for a reason that has nothing to do with a wrong number.
double atwaterKcal({
  required double protein,
  required double fat,
  required double carbs,
  double fibre = 0,
  double alcohol = 0,
}) {
  final netCarbs = carbs - fibre < 0 ? 0.0 : carbs - fibre;
  return protein * kProtein +
      fat * kFat +
      netCarbs * kCarbs +
      fibre * kFibre +
      alcohol * kAlcohol;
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
  double fibre = 0,
  double alcohol = 0,
}) {
  final implied = atwaterKcal(
    protein: protein,
    fat: fat,
    carbs: carbs,
    fibre: fibre,
    alcohol: alcohol,
  );
  final drift = (implied - kcal).abs();
  final relative = kcal * atwaterTolerance;
  return drift <= (relative > atwaterFloorKcal ? relative : atwaterFloorKcal);
}

/// The most a food's macros can weigh, per 100 g.
///
/// Fibre is not added on top of carbohydrate: where a source reports it
/// separately it is already inside the carbohydrate figure, and where it does
/// not it is absent. Adding it again is what turns a correct row of almonds
/// into 105 g of macro in a 100 g food.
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
