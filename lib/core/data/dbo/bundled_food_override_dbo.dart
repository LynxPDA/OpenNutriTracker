import 'package:hive_ce/hive.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/l10n/shipped_locales.dart';

part 'bundled_food_override_dbo.g.dart';

/// A user's correction to a row of the food table that ships in the APK.
///
/// The table itself is never touched. It is an asset, an app update replaces
/// it wholesale, and `builtin:<slug>` has to keep meaning the same food across
/// that replacement. So a correction is stored *beside* the row, keyed by its
/// `builtin:` id, and laid over the asset wherever the asset becomes a
/// `MealEntity`. That keeps one owner per fact: the asset owns the nutrition,
/// this owns only what the user changed.
///
/// Copying the row into the custom-meal library on first edit was the
/// alternative, and it is worse in a way that shows up months later: "гречка"
/// would exist twice, search would return both, and the id a logged intake
/// stored would stop pointing at one food.
///
/// **Append-only.** A field removed later is dead weight; a field renumbered
/// is someone's data gone. Every field is nullable or defaulted so a record
/// written by an older build still reads.
@HiveType(typeId: 24)
@JsonSerializable()
class BundledFoodOverrideDBO extends HiveObject {
  /// The `builtin:<slug>` id of the row being corrected. Never rewritten — a
  /// user who wants a different food is adding one, not re-keying this.
  @HiveField(0)
  final String builtinId;

  /// Only the locales the user rewrote. A name missing here keeps the
  /// asset's, so correcting the Russian name of a translated row does not
  /// blank its German one.
  @HiveField(1)
  final Map<String, String> names;

  /// The corrected values, per 100 g. Null means "keep the asset's number",
  /// which is different from `0` — "this food has no fat" is a correction, and
  /// losing it to a null check would make the form unable to record it.
  @HiveField(2)
  final double? kcal;

  @HiveField(3)
  final double? protein;

  @HiveField(4)
  final double? fat;

  @HiveField(5)
  final double? carbs;

  /// The user's own photo, relative to the documents directory
  /// (`meal_images/<slug>.webp`), or null when they have not attached one.
  @HiveField(6)
  final String? localImagePath;

  @HiveField(7)
  final DateTime updatedAt;

  BundledFoodOverrideDBO({
    required this.builtinId,
    this.names = const {},
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
    this.localImagePath,
    required this.updatedAt,
  });

  /// True when this override changes nothing.
  ///
  /// Such a record is never written: "reset to factory" is a delete, not a
  /// stored blank. Keeping the check here rather than in the caller means no
  /// code path can forget it.
  bool get isEmpty =>
      names.isEmpty &&
      kcal == null &&
      protein == null &&
      fat == null &&
      carbs == null &&
      localImagePath == null;

  /// The name to show in [locale], falling back to the asset's [fallback].
  ///
  /// A correction to one locale must not hide the row's name in the others:
  /// a German UI showing a row whose Russian name the user fixed still reads
  /// the asset's German one.
  String nameFor(String locale, String fallback) {
    final corrected = names[locale];
    if (corrected != null && corrected.trim().isNotEmpty) return corrected;

    // A correction to the row's canonical name (Russian, the table's own
    // language) is a correction to the food, not to one translation of it:
    // the user typed "Гречка зелёная" because "Гречка" was wrong, not because
    // the Russian string alone was. So a language the app ships inherits it
    // rather than showing a stale name the user just contradicted.
    //
    // A language the app does not ship is a different case. Its fallback is
    // not something the user reads in this app — it is what a caller outside
    // `shippedLocales` passed, and standing in the Russian correction would
    // claim a translation that does not exist.
    if (!shippedLocales.containsKey(locale)) return fallback;

    final russian = names['ru'];
    if (russian == null || russian.trim().isEmpty) return fallback;
    return russian;
  }

  BundledFoodOverrideDBO copyWith({
    Map<String, String>? names,
    double? kcal,
    double? protein,
    double? fat,
    double? carbs,
    String? localImagePath,
    bool clearLocalImagePath = false,
    DateTime? updatedAt,
  }) => BundledFoodOverrideDBO(
    builtinId: builtinId,
    names: names ?? this.names,
    kcal: kcal ?? this.kcal,
    protein: protein ?? this.protein,
    fat: fat ?? this.fat,
    carbs: carbs ?? this.carbs,
    localImagePath: clearLocalImagePath
        ? null
        : (localImagePath ?? this.localImagePath),
    updatedAt: updatedAt ?? this.updatedAt,
  );

  factory BundledFoodOverrideDBO.fromJson(Map<String, dynamic> json) =>
      _$BundledFoodOverrideDBOFromJson(json);

  Map<String, dynamic> toJson() => _$BundledFoodOverrideDBOToJson(this);
}
