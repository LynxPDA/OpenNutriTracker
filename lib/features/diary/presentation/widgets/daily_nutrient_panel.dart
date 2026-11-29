import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/calories_profile_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_progress_bar.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/dri_reference.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/core/utils/safe_url_launcher.dart';

/// Daily micronutrient summary that aggregates the nutrients reporters keep
/// asking for — fibre, sodium, saturated fat, sugar, calcium, iron, potassium,
/// vitamin D, vitamin B12, and magnesium — across the day's intake list and
/// renders each as a "value / reference" row with a small progress bar.
///
/// The references are sensible DRIs for an average adult (FDA Daily Values
/// where applicable). Iron and magnesium are gender-aware because the gap
/// between female and male DRIs is large enough that a single number would
/// mislead one group or the other.
///
/// As a follow-up to #160 the panel now supports two extra dimensions:
///   * a Day / Week SegmentedButton toggle. "Week" computes a 7-day rolling
///     average (today + the previous 6 days) so the user can see whether a
///     single low-iron day was actually an outlier; references stay the
///     same. The previous days' intakes are fetched via [GetIntakeUsecase]
///     in [didChangeDependencies] and again whenever [selectedDay] changes.
///   * a per-nutrient show/hide map persisted on [ConfigEntity]. Defaults to
///     "everything visible"; the user can hide individual nutrients from
///     Settings → Nutrients (see [NutrientPanelKeys]).
///
/// Computation is on the fly from [intakes] (plus the fetched week window
/// when Week is selected). PR #314 added the per-meal micronutrient fields
/// on [MealNutrimentsDBO]; this widget simply sums them.
class DailyNutrientPanel extends StatefulWidget {
  final List<IntakeEntity> intakes;

  /// The day the panel is summarising. Used as the anchor for the weekly
  /// rolling average (today + the previous 6 days). Defaults to "today".
  final DateTime? selectedDay;

  /// Forwarded from the diary day view so the panel can prefer the user's
  /// per-nutrient goals (set in Settings → Nutrient goals, #173) over
  /// the published daily references. Null on days the user hasn't tracked
  /// yet — in which case the panel falls back to the default DRIs.
  final TrackedDayEntity? trackedDay;

  const DailyNutrientPanel({
    super.key,
    required this.intakes,
    this.selectedDay,
    this.trackedDay,
  });

  // ---- Default daily references (#173) ----------------------------------
  // Published DRIs / FDA Daily Values used when the user hasn't set their
  // own target in Settings → Nutrient goals. Iron and magnesium default
  // to a gender-aware value; the rest are gender-neutral.
  static const double defaultFibreRefG = 30.0;
  static const double defaultSaturatedFatRefG = 20.0;
  static const double defaultSugarRefG = 50.0;
  static const double defaultSodiumRefMg = 2300.0;
  static const double defaultCalciumRefMg = 1000.0;
  static const double defaultPotassiumRefMg = 3500.0;
  static const double defaultVitaminDRefUg = 15.0;
  static const double defaultVitaminB12RefUg = 2.4;
  static const double defaultMagnesiumRefMg = 355.0; // non-binary midpoint

  // Adult references from the same IOM report the table below cites, at the
  // 19-50 band. Iron and magnesium stay gender-aware (see above); these are
  // the nutrients where the sexes share a number, so one value is honest.
  static const double defaultPhosphorusRefMg = 700.0;
  static const double defaultZincRefMg = 11.0; // men 11, women 8 — midpoint
  static const double defaultCopperRefMcg = 900.0;
  static const double defaultManganeseRefMg = 2.3;
  static const double defaultSeleniumRefMcg = 55.0;
  static const double defaultIodineRefMcg = 150.0;
  static const double defaultChromiumRefMcg = 35.0; // men 35, women 25
  static const double defaultMolybdenumRefMcg = 45.0;
  // Fluoride has an AI and a much lower UL; the AI is what a diet aims at.
  static const double defaultFluorideRefMcg = 3000.0;
  static const double defaultVitaminARefMcg = 900.0; // men 900, women 700
  static const double defaultVitaminCRefMg = 90.0; // men 90, women 75
  static const double defaultVitaminB1RefMg = 1.2; // men 1.2, women 1.1
  static const double defaultVitaminB2RefMg = 1.3; // men 1.3, women 1.1
  static const double defaultNiacinRefMg = 16.0; // men 16, women 14
  static const double defaultVitaminB5RefMg = 5.0;
  static const double defaultVitaminB6RefMg = 1.3;
  static const double defaultFolateRefMcg = 400.0;
  static const double defaultVitaminERefMg = 15.0;
  static const double defaultVitaminKRefMcg = 120.0; // men 120, women 90
  static const double defaultCholineRefMg = 550.0; // men 550, women 425
  static const double defaultBiotinRefMcg = 30.0;

  /// Pure helpers that prefer the user's [TrackedDayEntity] per-nutrient
  /// goal when set, falling back to the published default otherwise.
  /// Public because the unit test suite asserts each one in isolation.
  static double resolveFibreReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.fibreGoal ?? defaultFibreRefG;

  /// The reference used when the user has set no goal of their own: the
  /// IOM row for [user]'s age and gender (#245) when the table has one,
  /// else [fallback]. The panel and Settings -> Nutrient goals both read
  /// their defaults through here, so the two cannot disagree (#1365).
  static double defaultReferenceFor(
    String nutrientKey,
    UserEntity? user,
    double fallback,
  ) {
    if (user != null) {
      final dri = getReferenceFor(nutrient: nutrientKey, user: user);
      if (dri != null) return dri.amount;
    }
    return fallback;
  }

  static double resolveSatFatReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.satFatGoal ?? defaultSaturatedFatRefG;

  static double resolveSugarsReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.sugarsGoal ?? defaultSugarRefG;

  static double resolveSodiumReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.sodiumGoal ?? defaultSodiumRefMg;

  static double resolveCalciumReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.calciumGoal ?? defaultCalciumRefMg;

  /// Iron uses a gender-aware default that the caller supplies, since the
  /// female / male DRIs (18 vs 8 mg) are far enough apart that an averaged
  /// number would mislead one group.
  static double resolveIronReference(
    TrackedDayEntity? trackedDay,
    double genderDefault,
  ) => trackedDay?.ironGoal ?? genderDefault;

  static double resolvePotassiumReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.potassiumGoal ?? defaultPotassiumRefMg;

  static double resolveVitaminDReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.vitaminDGoal ?? defaultVitaminDRefUg;

  static double resolveVitaminB12Reference(TrackedDayEntity? trackedDay) =>
      trackedDay?.vitaminB12Goal ?? defaultVitaminB12RefUg;

  static double resolveMagnesiumReference(TrackedDayEntity? trackedDay) =>
      trackedDay?.magnesiumGoal ?? defaultMagnesiumRefMg;

  @override
  State<DailyNutrientPanel> createState() => _DailyNutrientPanelState();
}

class _DailyNutrientPanelState extends State<DailyNutrientPanel> {
  _NutrientView _view = _NutrientView.day;
  // Collapsed by default — see the build method's note on visual weight.
  // Persists for the lifetime of the screen; revisiting the day view
  // resets it, which feels right given how secondary the detail is.
  bool _expanded = false;

  Future<_PanelData>? _panelDataFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _panelDataFuture ??= _loadPanelData();
  }

  @override
  void didUpdateWidget(covariant DailyNutrientPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The parent passes a fresh intake list whenever the day changes or an
    // intake is added/removed. Refetch so the weekly average stays accurate
    // and the visibility map picks up any Settings edits.
    if (oldWidget.intakes != widget.intakes ||
        oldWidget.selectedDay != widget.selectedDay) {
      _panelDataFuture = _loadPanelData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_PanelData>(
      future: _panelDataFuture,
      builder: (context, snapshot) {
        final data = snapshot.data;
        // Render the daily view (no weekly history yet) while the future
        // resolves — keeps the panel from blank-flashing on every rebuild.
        return _buildPanel(context, data);
      },
    );
  }

  Future<_PanelData> _loadPanelData() async {
    UserEntity? user;
    try {
      user = await locator<GetUserUsecase>().getUserData();
    } catch (_) {
      // Pre-onboarding / tests: fall back to gender-neutral defaults.
      user = null;
    }

    Map<String, bool> visibility = const <String, bool>{};
    try {
      final config = await locator<GetConfigUsecase>().getConfig();
      visibility = config.nutrientPanelVisibility;
    } catch (_) {
      // Tests without the locator wired up — default to "all visible".
    }

    List<IntakeEntity> weekIntakes = widget.intakes;
    try {
      final anchor = widget.selectedDay ?? DateTime.now();
      weekIntakes = await _fetchLastSevenDaysIntakes(anchor);
    } catch (_) {
      // If the intake use case isn't registered (tests), the daily view
      // still works fine — fall back to whatever the parent gave us.
      weekIntakes = widget.intakes;
    }

    return _PanelData(
      user: user,
      visibility: visibility,
      weekIntakes: weekIntakes,
    );
  }

  Future<List<IntakeEntity>> _fetchLastSevenDaysIntakes(DateTime anchor) async {
    final getIntakeUsecase = locator<GetIntakeUsecase>();
    final all = <IntakeEntity>[];
    for (int dayOffset = 0; dayOffset < 7; dayOffset++) {
      final day = DateTime(
        anchor.year,
        anchor.month,
        anchor.day,
      ).subtract(Duration(days: dayOffset));
      all
        ..addAll(await getIntakeUsecase.getBreakfastIntakeByDay(day))
        ..addAll(await getIntakeUsecase.getLunchIntakeByDay(day))
        ..addAll(await getIntakeUsecase.getDinnerIntakeByDay(day))
        ..addAll(await getIntakeUsecase.getSnackIntakeByDay(day));
    }
    return all;
  }

  Widget _buildPanel(BuildContext context, _PanelData? data) {
    final user = data?.user;
    final visibility = data?.visibility ?? const <String, bool>{};
    // Pick the right source for totals. Daily view sums today's intakes;
    // weekly view sums the seven-day window and then divides each total by
    // seven to get an average daily intake.
    final isWeekly = _view == _NutrientView.week;
    final source = isWeekly
        ? (data?.weekIntakes ?? widget.intakes)
        : widget.intakes;
    final totals = NutrientPanelTotals.fromIntakes(source, weekly: isWeekly);
    final fiberG = totals.fiberG;
    final sodiumMg = totals.sodiumMg;
    final saturatedFatG = totals.saturatedFatG;
    final sugarG = totals.sugarG;
    final calciumMg = totals.calciumMg;
    final ironMg = totals.ironMg;
    final potassiumMg = totals.potassiumMg;
    final vitaminDMcg = totals.vitaminDMcg;
    final vitaminB12Mcg = totals.vitaminB12Mcg;
    final magnesiumMg = totals.magnesiumMg;

    // Reference values are sensible adult DRIs / FDA Daily Values. Iron's
    // reference uses UserEntity.gender so women see 18mg and men see 8mg;
    // magnesium follows the same gender-aware pattern (400/310). Non-binary
    // users get a midpoint, in line with the app's existing averaged-
    // reference convention for non-binary calculations.
    // Per-nutrient targets — route through the public resolver helpers so
    // the unit tests and the build method share a single source of truth.
    final td = widget.trackedDay;
    // Helper: prefer the per-day tracked override, then the IOM age-banded
    // DRI when a user record is available, then the gender-agnostic default
    // the panel has always used as a last resort. This keeps the existing
    // resolver helpers as the single source of truth for tests, but layers
    // the age-aware IOM lookup (#245) on top for users we know enough about.
    double resolveWithDri(
      double? Function() trackedOverride,
      String nutrientKey,
      double fallback,
    ) {
      return trackedOverride() ??
          DailyNutrientPanel.defaultReferenceFor(nutrientKey, user, fallback);
    }

    final fiberRefG = resolveWithDri(
      () => td?.fibreGoal,
      NutrientPanelKeys.fiber,
      DailyNutrientPanel.defaultFibreRefG,
    );
    final sodiumRefMg = resolveWithDri(
      () => td?.sodiumGoal,
      NutrientPanelKeys.sodium,
      DailyNutrientPanel.defaultSodiumRefMg,
    );
    // Saturated fat and sugars have no IOM RDA — the resolver helper still
    // returns the published FDA Daily Value as the fallback for both.
    final saturatedFatRefG = DailyNutrientPanel.resolveSatFatReference(td);
    final sugarRefG = DailyNutrientPanel.resolveSugarsReference(td);
    final calciumRefMg = resolveWithDri(
      () => td?.calciumGoal,
      NutrientPanelKeys.calcium,
      DailyNutrientPanel.defaultCalciumRefMg,
    );
    final ironRefMg = resolveWithDri(
      () => td?.ironGoal,
      NutrientPanelKeys.iron,
      _ironRefForUser(user),
    );
    final potassiumRefMg = resolveWithDri(
      () => td?.potassiumGoal,
      NutrientPanelKeys.potassium,
      DailyNutrientPanel.defaultPotassiumRefMg,
    );
    final vitaminDRefMcg = resolveWithDri(
      () => td?.vitaminDGoal,
      NutrientPanelKeys.vitaminD,
      DailyNutrientPanel.defaultVitaminDRefUg,
    );
    final vitaminB12RefMcg = resolveWithDri(
      () => td?.vitaminB12Goal,
      NutrientPanelKeys.vitaminB12,
      DailyNutrientPanel.defaultVitaminB12RefUg,
    );
    final magnesiumRefMg = resolveWithDri(
      () => td?.magnesiumGoal,
      NutrientPanelKeys.magnesium,
      _magnesiumRefForUser(user),
    );

    final s = S.of(context);
    final allRows = <_PanelRow>[
      _PanelRow(
        key: NutrientPanelKeys.fiber,
        label: s.fiberLabel,
        value: fiberG,
        reference: fiberRefG,
        unit: 'g',
        group: _PanelGroup.fatsAndSugars,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.sodium,
        label: s.sodiumLabel,
        value: sodiumMg,
        reference: sodiumRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: true,
      ),
      _PanelRow(
        key: NutrientPanelKeys.saturatedFat,
        label: s.saturatedFatLabel,
        value: saturatedFatG,
        reference: saturatedFatRefG,
        unit: 'g',
        group: _PanelGroup.fatsAndSugars,
        excessMatters: true,
      ),
      _PanelRow(
        key: NutrientPanelKeys.sugar,
        label: s.sugarLabel,
        value: sugarG,
        reference: sugarRefG,
        unit: 'g',
        group: _PanelGroup.fatsAndSugars,
        excessMatters: true,
      ),
      _PanelRow(
        key: NutrientPanelKeys.calcium,
        label: s.calciumLabel,
        value: calciumMg,
        reference: calciumRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.iron,
        label: s.ironLabel,
        value: ironMg,
        reference: ironRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.potassium,
        label: s.potassiumLabel,
        value: potassiumMg,
        reference: potassiumRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminD,
        label: s.vitaminDLabel,
        value: vitaminDMcg,
        reference: vitaminDRefMcg,
        unit: 'µg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminB12,
        label: s.vitaminB12Label,
        value: vitaminB12Mcg,
        reference: vitaminB12RefMcg,
        unit: 'µg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.magnesium,
        label: s.magnesiumLabel,
        value: magnesiumMg,
        reference: magnesiumRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.phosphorus,
        label: s.phosphorusLabel,
        value: totals.phosphorusMg,
        reference: DailyNutrientPanel.defaultPhosphorusRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.zinc,
        label: s.zincLabel,
        value: totals.zincMg,
        reference: DailyNutrientPanel.defaultZincRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.copper,
        label: s.copperLabel,
        value: totals.copperMcg,
        reference: DailyNutrientPanel.defaultCopperRefMcg,
        unit: 'µg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.manganese,
        label: s.manganeseLabel,
        value: totals.manganeseMg,
        reference: DailyNutrientPanel.defaultManganeseRefMg,
        unit: 'mg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.selenium,
        label: s.seleniumLabel,
        value: totals.seleniumMcg,
        reference: DailyNutrientPanel.defaultSeleniumRefMcg,
        unit: 'µg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.iodine,
        label: s.iodineLabel,
        value: totals.iodineMcg,
        reference: DailyNutrientPanel.defaultIodineRefMcg,
        unit: 'µg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.chromium,
        label: s.chromiumLabel,
        value: totals.chromiumMcg,
        reference: DailyNutrientPanel.defaultChromiumRefMcg,
        unit: 'µg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.molybdenum,
        label: s.molybdenumLabel,
        value: totals.molybdenumMcg,
        reference: DailyNutrientPanel.defaultMolybdenumRefMcg,
        unit: 'µg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.fluoride,
        label: s.fluorideLabel,
        value: totals.fluorideMcg,
        reference: DailyNutrientPanel.defaultFluorideRefMcg,
        unit: 'µg',
        group: _PanelGroup.minerals,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminA,
        label: s.vitaminALabel,
        value: totals.vitaminAMcg,
        reference: DailyNutrientPanel.defaultVitaminARefMcg,
        unit: 'µg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminC,
        label: s.vitaminCLabel,
        value: totals.vitaminCMg,
        reference: DailyNutrientPanel.defaultVitaminCRefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminB1,
        label: s.vitaminB1Label,
        value: totals.vitaminB1Mg,
        reference: DailyNutrientPanel.defaultVitaminB1RefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminB2,
        label: s.vitaminB2Label,
        value: totals.vitaminB2Mg,
        reference: DailyNutrientPanel.defaultVitaminB2RefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.niacin,
        label: s.niacinLabel,
        value: totals.niacinMg,
        reference: DailyNutrientPanel.defaultNiacinRefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminB5,
        label: s.vitaminB5Label,
        value: totals.vitaminB5Mg,
        reference: DailyNutrientPanel.defaultVitaminB5RefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminB6,
        label: s.vitaminB6Label,
        value: totals.vitaminB6Mg,
        reference: DailyNutrientPanel.defaultVitaminB6RefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.folate,
        label: s.folateLabel,
        value: totals.folateMcg,
        reference: DailyNutrientPanel.defaultFolateRefMcg,
        unit: 'µg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminE,
        label: s.vitaminELabel,
        value: totals.vitaminEMg,
        reference: DailyNutrientPanel.defaultVitaminERefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.vitaminK,
        label: s.vitaminKLabel,
        value: totals.vitaminKMcg,
        reference: DailyNutrientPanel.defaultVitaminKRefMcg,
        unit: 'µg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.choline,
        label: s.cholineLabel,
        value: totals.cholineMg,
        reference: DailyNutrientPanel.defaultCholineRefMg,
        unit: 'mg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
      _PanelRow(
        key: NutrientPanelKeys.biotin,
        label: s.biotinLabel,
        value: totals.biotinMcg,
        reference: DailyNutrientPanel.defaultBiotinRefMcg,
        unit: 'µg',
        group: _PanelGroup.vitamins,
        excessMatters: false,
      ),
    ];
    // Filter by the user's per-nutrient visibility setting. Anything not
    // mentioned in the map defaults to visible.
    final visibleRows = allRows
        .where((row) => visibility[row.key] ?? true)
        .toList();

    // Collapsed by default: the diary day view already carries a lot of
    // visual weight (kcal summary, macro circles, sortable meal sections),
    // so the nutrient detail sits inside an ExpansionTile and only reveals
    // itself when the user explicitly opens it. The header still shows
    // "Today's nutrients" so the affordance is discoverable.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    // A heading per group, and only for groups that still have a visible row:
    // hiding every vitamin should not leave a "Vitamins" caption over nothing.
    final groupedRows = <Widget>[];
    for (final group in _PanelGroup.values) {
      final inGroup = visibleRows.where((row) => row.group == group).toList();
      if (inGroup.isEmpty) continue;
      groupedRows.add(
        Padding(
          padding: const EdgeInsets.only(
            top: Dimens.spacing12,
            bottom: Dimens.spacing4,
          ),
          // Full width so the heading starts at the same left edge as the
          // nutrient rows below it. Centred, it read as a stray caption
          // floating between two nutrients instead of a section label.
          child: SizedBox(
            width: double.infinity,
            child: Text(
              group.label(s),
              textAlign: TextAlign.start,
              style: textTheme.labelSmall?.copyWith(
                color: palette.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      );
      groupedRows.addAll(
        inGroup.map(
          (row) => _NutrientRow(
            label: row.label,
            value: row.value,
            reference: row.reference,
            unit: row.unit,
            excessMatters: row.excessMatters,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Dimens.spacing16,
        Dimens.spacing8,
        Dimens.spacing16,
        Dimens.spacing4,
      ),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing8),
        child: Theme(
          // Strips the dividers ExpansionTile would otherwise draw above and
          // below itself — they fight with the calm card surface the panel
          // now sits inside.
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            shape: const RoundedRectangleBorder(
              borderRadius: Dimens.borderRadiusL,
            ),
            collapsedShape: const RoundedRectangleBorder(
              borderRadius: Dimens.borderRadiusL,
            ),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: Dimens.spacing12,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(
              Dimens.spacing12,
              0.0,
              Dimens.spacing12,
              Dimens.spacing16,
            ),
            title: Row(
              children: [
                Expanded(
                  child: AutoSizeText(
                    s.diaryNutrientPanelTitle,
                    maxLines: 1,
                    minFontSize: 12,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                // Inline info icon. Tapping it pops the data-disclaimer
                // dialog without expanding the panel — IconButton's own
                // InkResponse consumes the pointer event, so the
                // surrounding ExpansionTile doesn't toggle.
                Semantics(
                  identifier: 'dri-panel-info',
                  child: IconButton(
                    tooltip: s.driPanelInfoTitle,
                    icon: Icon(
                      Icons.info_outline_rounded,
                      size: 22,
                      color: palette.textMuted,
                    ),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Dimens.spacing8,
                    ),
                    onPressed: () => _showDataDisclaimer(context, s),
                  ),
                ),
              ],
            ),
            initiallyExpanded: _expanded,
            onExpansionChanged: (open) => setState(() => _expanded = open),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: SegmentedButton<_NutrientView>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  showSelectedIcon: false,
                  segments: <ButtonSegment<_NutrientView>>[
                    ButtonSegment(
                      value: _NutrientView.day,
                      label: Text(s.nutrientPanelDayLabel),
                    ),
                    ButtonSegment(
                      value: _NutrientView.week,
                      label: Text(s.nutrientPanelWeekLabel),
                    ),
                  ],
                  selected: <_NutrientView>{_view},
                  onSelectionChanged: (selection) {
                    setState(() => _view = selection.first);
                  },
                ),
              ),
              const SizedBox(height: Dimens.spacing8),
              if (visibleRows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: Dimens.spacing4,
                  ),
                  child: Text(
                    s.nutrientPanelAllHiddenLabel,
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.textMuted,
                    ),
                  ),
                )
              else
                ...groupedRows,
            ],
          ),
        ),
      ),
    );
  }

  void _showDataDisclaimer(BuildContext context, S s) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(Icons.info_outline),
          title: Text(s.driPanelInfoTitle),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.driPanelInfoBody),
                const SizedBox(height: 12.0),
                Text(s.diaryNutrientPanelDataDisclaimer),
                const SizedBox(height: 16.0),
                Semantics(
                  identifier: 'dri-panel-info-link',
                  child: InkWell(
                    // Best-effort link launch: silently no-ops if the platform
                    // cannot open the URL, which is friendlier than throwing
                    // in front of the user.
                    onTap: () => tryLaunchExternalUrl(driSourceUrl),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Text(
                        s.driPanelInfoLinkLabel,
                        style: Theme.of(dialogContext).textTheme.bodyMedium
                            ?.copyWith(
                              color: Theme.of(
                                dialogContext,
                              ).colorScheme.primary,
                              decoration: TextDecoration.underline,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(s.dialogOKLabel),
            ),
          ],
        );
      },
    );
  }

  // Gender-aware defaults for the two nutrients where female / male DRIs
  // disagree substantively. Non-binary users route through their chosen
  // [CaloriesProfileEntity] just like the calorie calculation does
  // (see [TDEECalc.getTDEEKcalIOM2005]): Estrogen-typical → female value,
  // Testosterone-typical → male value, Averaged (default) → midpoint.
  // This keeps a single source of truth for what "non-binary → which
  // reference" means across the app, rather than the nutrient panel
  // silently disagreeing with the calorie panel a few sections above.
  static double _ironRefForUser(UserEntity? user) {
    const female = 18.0;
    const male = 8.0;
    const averaged = 14.0;
    return _dispatchGenderReference(
      user,
      female: female,
      male: male,
      averaged: averaged,
    );
  }

  static double _magnesiumRefForUser(UserEntity? user) {
    const female = 310.0;
    const male = 400.0;
    const averaged = 355.0;
    return _dispatchGenderReference(
      user,
      female: female,
      male: male,
      averaged: averaged,
    );
  }

  static double _dispatchGenderReference(
    UserEntity? user, {
    required double female,
    required double male,
    required double averaged,
  }) {
    if (user == null) return averaged;
    switch (user.gender) {
      case UserGenderEntity.female:
        return female;
      case UserGenderEntity.male:
        return male;
      case UserGenderEntity.nonBinary:
        switch (user.caloriesProfile ?? CaloriesProfileEntity.averaged) {
          case CaloriesProfileEntity.averaged:
            return averaged;
          case CaloriesProfileEntity.estrogenTypical:
            return female;
          case CaloriesProfileEntity.testosteroneTypical:
            return male;
        }
    }
  }
}

enum _NutrientView { day, week }

/// Pure-function helper that aggregates a list of intakes into per-nutrient
/// totals. Pulled out of the widget so unit tests can exercise it directly
/// without spinning up a Flutter binding. `weekly: true` divides every total
/// by 7 to convert a seven-day window into an average daily intake.
class NutrientPanelTotals {
  final double fiberG;
  final double sodiumMg;
  final double saturatedFatG;
  final double sugarG;
  final double calciumMg;
  final double ironMg;
  final double potassiumMg;
  final double vitaminDMcg;
  final double vitaminB12Mcg;
  final double magnesiumMg;
  final double phosphorusMg;
  final double zincMg;
  final double copperMcg;
  final double manganeseMg;
  final double seleniumMcg;
  final double iodineMcg;
  final double chromiumMcg;
  final double molybdenumMcg;
  final double fluorideMcg;
  final double vitaminAMcg;
  final double vitaminCMg;
  final double vitaminB1Mg;
  final double vitaminB2Mg;
  final double niacinMg;
  final double vitaminB5Mg;
  final double vitaminB6Mg;
  final double folateMcg;
  final double vitaminEMg;
  final double vitaminKMcg;
  final double cholineMg;
  final double biotinMcg;

  const NutrientPanelTotals({
    required this.fiberG,
    required this.sodiumMg,
    required this.saturatedFatG,
    required this.sugarG,
    required this.calciumMg,
    required this.ironMg,
    required this.potassiumMg,
    required this.vitaminDMcg,
    required this.vitaminB12Mcg,
    required this.magnesiumMg,
    required this.phosphorusMg,
    required this.zincMg,
    required this.copperMcg,
    required this.manganeseMg,
    required this.seleniumMcg,
    required this.iodineMcg,
    required this.chromiumMcg,
    required this.molybdenumMcg,
    required this.fluorideMcg,
    required this.vitaminAMcg,
    required this.vitaminCMg,
    required this.vitaminB1Mg,
    required this.vitaminB2Mg,
    required this.niacinMg,
    required this.vitaminB5Mg,
    required this.vitaminB6Mg,
    required this.folateMcg,
    required this.vitaminEMg,
    required this.vitaminKMcg,
    required this.cholineMg,
    required this.biotinMcg,
  });

  factory NutrientPanelTotals.fromIntakes(
    List<IntakeEntity> intakes, {
    bool weekly = false,
  }) {
    final divisor = weekly ? 7.0 : 1.0;
    double sum(double? Function(MealNutrimentsEntity n) pick) {
      return intakes.fold<double>(0, (running, intake) {
            final per100 = pick(intake.meal.nutriments);
            if (per100 == null) return running;
            return running + intake.amount * per100 / 100.0;
          }) /
          divisor;
    }

    return NutrientPanelTotals(
      fiberG: sum((n) => n.fiber100),
      sodiumMg: sum((n) => n.sodium100),
      saturatedFatG: sum((n) => n.saturatedFat100),
      sugarG: sum((n) => n.sugars100),
      calciumMg: sum((n) => n.calcium100),
      ironMg: sum((n) => n.iron100),
      potassiumMg: sum((n) => n.potassium100),
      vitaminDMcg: sum((n) => n.vitaminD100),
      vitaminB12Mcg: sum((n) => n.vitaminB12100),
      magnesiumMg: sum((n) => n.magnesium100),
      phosphorusMg: sum((n) => n.phosphorus100),
      zincMg: sum((n) => n.zinc100),
      copperMcg: sum((n) => n.copper100),
      manganeseMg: sum((n) => n.manganese100),
      seleniumMcg: sum((n) => n.selenium100),
      iodineMcg: sum((n) => n.iodine100),
      chromiumMcg: sum((n) => n.chromium100),
      molybdenumMcg: sum((n) => n.molybdenum100),
      fluorideMcg: sum((n) => n.fluoride100),
      vitaminAMcg: sum((n) => n.vitaminA100),
      vitaminCMg: sum((n) => n.vitaminC100),
      vitaminB1Mg: sum((n) => n.vitaminB1100),
      vitaminB2Mg: sum((n) => n.vitaminB2100),
      niacinMg: sum((n) => n.niacin100),
      vitaminB5Mg: sum((n) => n.vitaminB5100),
      vitaminB6Mg: sum((n) => n.vitaminB6100),
      folateMcg: sum((n) => n.folate100),
      vitaminEMg: sum((n) => n.vitaminE100),
      vitaminKMcg: sum((n) => n.vitaminK100),
      cholineMg: sum((n) => n.choline100),
      biotinMcg: sum((n) => n.biotin100),
    );
  }
}

/// Stable identifiers for the panel's nutrient rows. These are the keys the
/// per-nutrient visibility map uses on [ConfigEntity], so renaming any of
/// them is a backward-incompatible change: existing visibility overrides
/// would silently lose their associations.
class NutrientPanelKeys {
  NutrientPanelKeys._();

  static const String fiber = 'fiber';
  static const String sodium = 'sodium';
  static const String saturatedFat = 'saturated_fat';
  static const String sugar = 'sugar';
  static const String calcium = 'calcium';
  static const String iron = 'iron';
  static const String potassium = 'potassium';
  static const String vitaminD = 'vitamin_d';
  static const String vitaminB12 = 'vitamin_b12';
  static const String magnesium = 'magnesium';
  static const String phosphorus = 'phosphorus';
  static const String zinc = 'zinc';
  static const String copper = 'copper';
  static const String manganese = 'manganese';
  static const String selenium = 'selenium';
  static const String iodine = 'iodine';
  static const String chromium = 'chromium';
  static const String molybdenum = 'molybdenum';
  static const String fluoride = 'fluoride';
  static const String vitaminA = 'vitaminA';
  static const String vitaminC = 'vitaminC';
  static const String vitaminB1 = 'vitaminB1';
  static const String vitaminB2 = 'vitaminB2';
  static const String niacin = 'niacin';
  static const String vitaminB5 = 'vitaminB5';
  static const String vitaminB6 = 'vitaminB6';
  static const String folate = 'folate';
  static const String vitaminE = 'vitaminE';
  static const String vitaminK = 'vitaminK';
  static const String choline = 'choline';
  static const String biotin = 'biotin';

  static const List<String> all = <String>[
    fiber,
    sodium,
    saturatedFat,
    sugar,
    calcium,
    iron,
    potassium,
    vitaminD,
    vitaminB12,
    magnesium,
      phosphorus, zinc, copper, manganese, selenium, iodine, chromium, molybdenum, fluoride, vitaminA, vitaminC, vitaminB1, vitaminB2, niacin, vitaminB5, vitaminB6, folate, vitaminE, vitaminK, choline, biotin,
  ];
}

class _PanelData {
  final UserEntity? user;
  final Map<String, bool> visibility;
  final List<IntakeEntity> weekIntakes;

  _PanelData({
    required this.user,
    required this.visibility,
    required this.weekIntakes,
  });
}

class _PanelRow {
  final String key;
  final String label;
  final double value;
  final double reference;
  final String unit;
  final bool excessMatters;

  /// Which heading this row is listed under: "Minerals", "Vitamins", or
  /// "Fats and sugars". The panel carries two dozen nutrients and a flat list
  /// makes a reader scan every row to find the one they came for; three
  /// headings cost two lines each and turn that scan into a pick.
  final _PanelGroup group;

  _PanelRow({
    required this.key,
    required this.label,
    required this.value,
    required this.reference,
    required this.unit,
    required this.excessMatters,
    required this.group,
  });
}

/// The headings the nutrient panel lists its rows under, in display order.
enum _PanelGroup {
  minerals('nutrientGroupMinerals'),
  vitamins('nutrientGroupVitamins'),
  fatsAndSugars('nutrientGroupFatsAndSugars');

  const _PanelGroup(this.labelKey);

  /// ARB key of the heading. Resolved through [S] at render time so the
  /// grouping does not hard-code English in the widget tree.
  final String labelKey;

  /// The translated heading for this group.
  String label(S s) => switch (this) {
    _PanelGroup.minerals => s.nutrientGroupMinerals,
    _PanelGroup.vitamins => s.nutrientGroupVitamins,
    _PanelGroup.fatsAndSugars => s.nutrientGroupFatsAndSugars,
  };
}

class _NutrientRow extends StatelessWidget {
  final String label;
  final double value;
  final double reference;
  final String unit;

  /// Whether going over the reference is a problem (sodium, saturated fat,
  /// sugar) versus simply not meeting a target (fibre, calcium, iron,
  /// potassium, vitamin D, vitamin B12, magnesium). Affects the colour the
  /// bar turns when the user goes over.
  final bool excessMatters;

  const _NutrientRow({
    required this.label,
    required this.value,
    required this.reference,
    required this.unit,
    required this.excessMatters,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final ratio = reference > 0 ? value / reference : 0.0;
    final color = _colorForRatio(context, ratio);
    final valueLabel =
        '${value.toStringAsFixed(value >= 10 ? 0 : 1)}'
        ' / ${reference.toStringAsFixed(reference >= 10 ? 0 : 1)}$unit';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: textTheme.bodyMedium?.copyWith(
                    color: palette.textStrong,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // For ceiling nutrients (sodium, saturated fat, sugar) the
                  // reference is a limit to stay under, not a target to reach.
                  // A small qualifier says so, since the bare "x / y" reads as
                  // a goal otherwise.
                  if (excessMatters) ...[
                    Text(
                      s.nutrientPanelLimitLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: palette.textMuted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(width: Dimens.spacing4),
                  ],
                  Text(
                    valueLabel,
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.textStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing8),
          // A ceiling nutrient (sodium, sugar) already turns the whole bar
          // the error colour once it is crossed, so its overshoot needs no
          // second shade — the bar is red in full. A floor reference reads
          // as "reached", and there the extra grams have to be visible.
          GoalProgressBar(
            value: value,
            goal: reference,
            color: color,
            minHeight: 8.0,
            overshootColor: excessMatters ? color : null,
          ),
        ],
      ),
    );
  }

  Color _colorForRatio(BuildContext context, double ratio) {
    final scheme = Theme.of(context).colorScheme;
    if (excessMatters) {
      // Sodium / saturated fat / sugar: amber as you approach the reference,
      // red once you cross it, green while comfortably below.
      if (ratio >= 1.0) return scheme.error;
      if (ratio >= 0.8) return Colors.amber.shade700;
      return scheme.primary;
    } else {
      // Fibre / calcium / iron / potassium / vitamin D / B12 / magnesium:
      // amber while still well short of the reference, primary green once
      // you reach it. Going over isn't a concern at these values from food
      // alone.
      if (ratio >= 1.0) return scheme.primary;
      if (ratio >= 0.5) return Colors.amber.shade700;
      return scheme.primary.withValues(alpha: 0.6);
    }
  }
}
