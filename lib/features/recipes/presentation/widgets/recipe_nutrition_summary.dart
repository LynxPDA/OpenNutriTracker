import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/meal_detail_nutriments_table.dart'
    show missingNutrientPlaceholder;
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

class RecipeNutritionSummary extends StatelessWidget {
  final MealNutrimentsEntity nutrimentsPer100;
  final double totalWeightG;

  const RecipeNutritionSummary({
    super.key,
    required this.nutrimentsPer100,
    required this.totalWeightG,
  });

  /// The recipe's total for one nutrient, or null when an ingredient list
  /// left the value unknown.
  ///
  /// Null propagates deliberately: a recipe whose ingredients never stated
  /// carbohydrate has no carbohydrate total, and printing 0 g turns "nobody
  /// told us" into "there is none". The cell renders the unknown as the same
  /// dash the detail screen uses.
  double? _total(double? per100) {
    if (per100 == null) return null;
    return per100 * totalWeightG / 100;
  }

  /// One figure on the per-100 g line: the value, or a dash when the
  /// ingredients never supplied it. [raw] is the stored ?? value that
  /// [display] was derived from — the kJ render path needs both.
  String _per100(double? raw, double? display, int decimals) {
    if (raw == null || display == null) return missingNutrientPlaceholder;
    return display.toStringAsFixed(decimals);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final accent = theme.colorScheme.primary;
    // #177: energy values are stored as kcal; only the rendering layer
    // applies the kJ conversion when the user has selected that unit.
    final usesKilojoules = context.watch<EnergyUnitProvider>().usesKilojoules;
    final energyLabel = usesKilojoules ? s.kjLabel : s.kcalLabel;
    final energyTotalKcal = _total(nutrimentsPer100.energyKcal100);
    // Kept nullable straight through: an unknown energy total has to reach
    // the cell as unknown, not as a converted zero.
    final energyTotalDisplay = energyTotalKcal == null
        ? null
        : (usesKilojoules
              ? UnitCalc.kcalToKj(energyTotalKcal)
              : energyTotalKcal);
    final energyPer100Kcal = nutrimentsPer100.energyKcal100 ?? 0;
    final energyPer100Display = usesKilojoules
        ? UnitCalc.kcalToKj(energyPer100Kcal)
        : energyPer100Kcal;
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.recipeNutritionPreviewLabel,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: Dimens.spacing16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: _NutrientCell(
                  value: energyTotalDisplay,
                  label: energyLabel,
                  color: accent,
                  palette: palette,
                ),
              ),
              Expanded(
                child: _NutrientCell(
                  value: _total(nutrimentsPer100.carbohydrates100),
                  label: '${s.carbsLabel} ${s.gramUnit}',
                  color: palette.carbs,
                  palette: palette,
                ),
              ),
              Expanded(
                child: _NutrientCell(
                  value: _total(nutrimentsPer100.fat100),
                  label: '${s.fatLabel} ${s.gramUnit}',
                  color: palette.fat,
                  palette: palette,
                ),
              ),
              Expanded(
                child: _NutrientCell(
                  value: _total(nutrimentsPer100.proteins100),
                  label: '${s.proteinLabel} ${s.gramUnit}',
                  color: palette.protein,
                  palette: palette,
                ),
              ),
            ],
          ),
          Divider(height: Dimens.spacing24 + Dimens.spacing8, color: palette.border),
          Text(
            '${s.recipeNutritionPer100Label} · '
            '${_per100(nutrimentsPer100.energyKcal100, energyPer100Display, 0)} $energyLabel · '
            '${s.carbsLabelShort.toUpperCase()} ${_per100(nutrimentsPer100.carbohydrates100, nutrimentsPer100.carbohydrates100, 1)} ${s.gramUnit} · '
            '${s.fatLabelShort.toUpperCase()} ${_per100(nutrimentsPer100.fat100, nutrimentsPer100.fat100, 1)} ${s.gramUnit} · '
            '${s.proteinLabelShort.toUpperCase()} ${_per100(nutrimentsPer100.proteins100, nutrimentsPer100.proteins100, 1)} ${s.gramUnit}',
            style: theme.textTheme.bodySmall?.copyWith(color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

class _NutrientCell extends StatelessWidget {
  /// Null when an ingredient left the nutrient unknown; drawn as a dash.
  final double? value;
  final String label;
  final Color color;
  final AppPalette palette;

  const _NutrientCell({
    required this.value,
    required this.label,
    required this.color,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(
          value?.toStringAsFixed(0) ?? missingNutrientPlaceholder,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.titleLarge?.copyWith(color: color, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        // A word too wide for its cell at a large font shrinks rather than
        // losing its end ("Protei…").
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: palette.textMuted),
          ),
        ),
      ],
    );
  }
}
