/// One place the food search can draw from.
///
/// After the Supabase backend was removed the set is short: the device's own
/// tiers (own products, recipes, the bundled table) plus Open Food Facts.
/// Every one of them has a switch, and every switch filters something. A
/// picker listing databases the app cannot reach would be a row of switches
/// that change nothing, which is what this replaced.
///
/// The diary is deliberately not a source. It was listed once, as "foods you
/// have already logged, which stay searchable after their template is
/// deleted", but nothing searched it under that key: a logged food is reached
/// through Recent and the custom-meal library, neither of which this screen
/// controls. The switch changed nothing, which is exactly the fault this list
/// was rebuilt to remove.
enum FoodSourceEntity {
  /// Foods the user created or saved — the CustomMealBox.
  ownProducts('own_products'),

  /// User-authored composite meals.
  recipes('recipes'),

  /// The bundled offline base table.
  bundled('bundled'),

  /// Open Food Facts: text search and barcode lookup.
  off('off');

  /// The key this source is stored under in
  /// `ConfigDBO.foodSourceToggles` (Hive field 31).
  ///
  /// **These strings are persisted.** A locale-independent code, never a
  /// label, and never renamed on a whim: an install that switched a source
  /// off holds the old key, and a rename would silently switch it back on.
  final String code;

  const FoodSourceEntity(this.code);

  /// The source's public site, opened by the info button beside its switch.
  ///
  /// Null for the device's own tiers: they have no site to read, and a button
  /// that opened nothing would be worse than none.
  String? get infoUrl => switch (this) {
    FoodSourceEntity.off => 'https://world.openfoodfacts.org',
    FoodSourceEntity.ownProducts ||
    FoodSourceEntity.recipes ||
    FoodSourceEntity.bundled => null,
  };

  /// Sources with a switch in the picker.
  ///
  /// Open Food Facts is excluded because it is the only online source left
  /// and the only one that can answer a barcode — switching it off would
  /// leave the scanner with nothing to ask. It is shown as a fixed row
  /// instead, so the list still says where results come from.
  static const List<FoodSourceEntity> selectable = [
    ownProducts,
    recipes,
    bundled,
  ];

  /// Everything above, in the order the picker and the docs present it.
  static const List<FoodSourceEntity> all = [
    ownProducts,
    recipes,
    bundled,
    off,
  ];

  /// The source a stored code names, or null for a code this build does not
  /// know. Unknown is expected, not an error: an earlier install may still
  /// carry `fdc_foundation`, `bls` and friends, and those must not stop the
  /// rest of the map from being read.
  static FoodSourceEntity? fromCode(String code) {
    for (final source in values) {
      if (source.code == code) return source;
    }
    return null;
  }
}
