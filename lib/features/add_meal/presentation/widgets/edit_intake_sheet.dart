import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/sheet_bottom_inset.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/log_tray.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/meal_detail/util/meal_quantity_converter.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Changes the amount of a food that is already logged.
///
/// Returns the new amount in the food's base unit (grams or millilitres), or
/// null when dismissed. Every caller stores that number directly on the
/// intake, so the conversion happens here rather than at each call site.
Future<double?> showEditIntakeSheet(
  BuildContext context, {
  required IntakeEntity intake,
  bool usesImperialUnits = false,
}) {
  return showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    builder: (_) => EditIntakeSheet(
      intake: intake,
      usesImperialUnits: usesImperialUnits,
    ),
  );
}

class EditIntakeSheet extends StatefulWidget {
  final IntakeEntity intake;
  final bool usesImperialUnits;

  const EditIntakeSheet({
    super.key,
    required this.intake,
    this.usesImperialUnits = false,
  });

  @override
  State<EditIntakeSheet> createState() => _EditIntakeSheetState();
}

class _EditIntakeSheetState extends State<EditIntakeSheet> {
  late final TextEditingController _amountController;
  late String _unit;

  MealEntity get _meal => widget.intake.meal;

  @override
  void initState() {
    super.initState();
    _unit = _baseUnit(_meal);
    _amountController = TextEditingController(
      text: _formatQuantity(widget.intake.amount),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  /// The unit the stored amount is already expressed in.
  ///
  /// Imperial users edit in ounces, so the field opens on `oz`/`fl.oz` and the
  /// stored grams are shown converted — the number on screen is then the
  /// number they would have typed.
  String _baseUnit(MealEntity meal) {
    if (meal.isLiquid) {
      return widget.usesImperialUnits
          ? UnitDropdownItem.flOz.toString()
          : UnitDropdownItem.ml.toString();
    }
    if (meal.isSolid) {
      return widget.usesImperialUnits
          ? UnitDropdownItem.oz.toString()
          : UnitDropdownItem.g.toString();
    }
    return UnitDropdownItem.gml.toString();
  }

  double? get _typedAmount {
    final amount = double.tryParse(
      _amountController.text.replaceAll(',', '.'),
    );
    return (amount == null || amount <= 0) ? null : amount;
  }

  /// Units this food can be entered in. The base unit always, a named serving
  /// when the food carries one, and the imperial unit for the matching kind.
  List<String> _units(MealEntity meal) {
    final base = _baseUnit(meal);
    final units = <String>[base];
    if (meal.scalableServingQuantity != null) {
      units.add(UnitDropdownItem.serving.toString());
    }
    if (widget.usesImperialUnits) {
      // The base unit is already imperial; offer the metric one so a user who
      // thinks in grams for this food can still type it.
      units.add(
        meal.isLiquid
            ? UnitDropdownItem.ml.toString()
            : UnitDropdownItem.g.toString(),
      );
    } else if (meal.isLiquid) {
      units.add(UnitDropdownItem.flOz.toString());
    } else if (meal.isSolid) {
      units.add(UnitDropdownItem.oz.toString());
    } else {
      units.add(UnitDropdownItem.oz.toString());
      units.add(UnitDropdownItem.flOz.toString());
    }
    return units;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final s = S.of(context);
    final fieldBorder = OutlineInputBorder(
      borderRadius: Dimens.borderRadiusS,
      borderSide: BorderSide(color: palette.border, width: Dimens.hairline),
    );

    final typed = _typedAmount;
    final kcal = typed == null ? null : kcalForQuantity(typed, _unit, _meal);
    final units = _units(_meal);

    return Padding(
      padding: EdgeInsets.only(bottom: sheetBottomInset(context)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing24,
          Dimens.spacing24,
          Dimens.spacing24,
          Dimens.spacing16,
        ),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(Dimens.radiusXL),
            topRight: Radius.circular(Dimens.radiusXL),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: Dimens.spacing20),
            // Which food this number belongs to. The dialog this replaces
            // never said, so two open cards were indistinguishable.
            Text(
              _meal.name ?? '?',
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: Dimens.spacing16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _amountController,
                    autofocus: false,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+([.,]\d{0,2})?$'),
                      ),
                    ],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: s.quantityLabel,
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                    ),
                  ),
                ),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    itemHeight: null,
                    initialValue: _unit,
                    borderRadius: Dimens.borderRadiusM,
                    decoration: InputDecoration(
                      labelText: s.recipeIngredientUnitLabel,
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                    ),
                    items: [
                      for (final unit in units)
                        DropdownMenuItem(
                          value: unit,
                          child: Text(
                            logTrayUnitLabel(context, unit, _meal),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _unit = value);
                    },
                  ),
                ),
              ],
            ),
            if (kcal != null) ...[
              const SizedBox(height: Dimens.spacing16),
              Text(
                '${EnergyDisplay.formatWithUnit(context, kcal)} · '
                '${s.carbsLabelShort.toUpperCase()} '
                '${_macro('carbs')}  '
                '${s.fatLabelShort.toUpperCase()} ${_macro('fat')}  '
                '${s.proteinLabelShort.toUpperCase()} ${_macro('protein')}',
                style: textTheme.bodyMedium?.copyWith(
                  color: palette.textMuted,
                ),
              ),
            ],
            const SizedBox(height: Dimens.spacing24),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(s.dialogCancelLabel),
                  ),
                ),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: Semantics(
                    identifier: 'edit-intake-save',
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: Dimens.spacing16,
                        ),
                        shape: Dimens.shapeM,
                      ),
                      // Nothing to save while the field is empty or invalid.
                      onPressed: typed == null ? null : _onConfirm,
                      child: Text(s.buttonSaveLabel),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimens.spacing8),
          ],
        ),
      ),
    );
  }

  /// One macro for the typed amount, in whole grams.
  String _macro(String which) {
    final typed = _typedAmount;
    if (typed == null) return '0';
    final base = convertQuantityToBaseUnit(typed, _unit, _meal);
    final perUnit = switch (which) {
      'carbs' => _meal.nutriments.carbohydratesPerUnit,
      'fat' => _meal.nutriments.fatPerUnit,
      _ => _meal.nutriments.proteinsPerUnit,
    };
    if (perUnit == null) return '-';
    return (base * perUnit).round().toString();
  }

  void _onConfirm() {
    final typed = _typedAmount;
    if (typed == null) return;
    Navigator.of(context).pop(convertQuantityToBaseUnit(typed, _unit, _meal));
  }
}

/// A round amount reads as "127", not "127.00".
String _formatQuantity(double value) {
  final rounded = (value * 100).round() / 100;
  return rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toString();
}
