import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/sheet_bottom_inset.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/log_tray.dart';
import 'package:opennutritracker/features/add_meal/util/portion_unit.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/meal_detail/util/meal_quantity_converter.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What the tray row's sheet came back with: the amount the user typed, in
/// the unit they typed it in, already named ready for the row.
class LogTrayQuantityEdit {
  final double amount;
  final String amountLabel;

  const LogTrayQuantityEdit({required this.amount, required this.amountLabel});
}

/// Asks for a new quantity for one food already on the "To log" list.
///
/// The row is the only place the amount can be fixed without deleting the
/// food and searching for it again, so this is deliberately narrow: an
/// amount, a unit, and the energy that follows from them. Nothing else about
/// the food is editable.
///
/// Returns null when dismissed or when the amount does not parse, leaving the
/// row untouched.
Future<LogTrayQuantityEdit?> showLogTrayQuantitySheet(
  BuildContext context,
  LogTrayItem item,
) {
  return showModalBottomSheet<LogTrayQuantityEdit>(
    context: context,
    isScrollControlled: true,
    builder: (_) => LogTrayQuantitySheet(item: item),
  );
}

class LogTrayQuantitySheet extends StatefulWidget {
  final LogTrayItem item;

  const LogTrayQuantitySheet({super.key, required this.item});

  @override
  State<LogTrayQuantitySheet> createState() => LogTrayQuantitySheetState();
}

class LogTrayQuantitySheetState extends State<LogTrayQuantitySheet> {
  late final TextEditingController _amountController;
  late String _unit;

  @override
  void initState() {
    super.initState();
    // The row stores the amount in grams/millilitres, whatever the user
    // originally typed. So the field opens on that base unit showing the
    // real figure, rather than claiming the original unit and needing a
    // conversion that the stored item can no longer reproduce.
    _unit = storedUnit(widget.item.unit);
    _amountController = TextEditingController(
      text: _formatQuantity(widget.item.amount),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double? get _typedAmount {
    final amount = double.tryParse(
      _amountController.text.replaceAll(',', '.'),
    );
    return (amount == null || amount <= 0) ? null : amount;
  }

  /// Units this food can actually be entered in. `g` and `ml` describe the
  /// base the row already stores; the rest convert through
  /// [convertQuantityToBaseUnit], which is the same path the detail screen
  /// uses.
  List<String> _units(MealEntity meal) {
    final units = <String>[];
    if (meal.scalableServingQuantity != null) {
      units.add(UnitDropdownItem.serving.toString());
    }
    if (meal.isLiquid) {
      units.add(UnitDropdownItem.ml.toString());
      units.add(UnitDropdownItem.flOz.toString());
    } else if (meal.isSolid) {
      units.add(UnitDropdownItem.g.toString());
      units.add(UnitDropdownItem.oz.toString());
    } else {
      // A food that is neither (the backend's "g/ml" case) can be weighed or
      // measured, and the row's stored unit says which one it meant.
      units.add(UnitDropdownItem.gml.toString());
      units.add(UnitDropdownItem.oz.toString());
      units.add(UnitDropdownItem.flOz.toString());
    }
    // A food whose own portion is the stored unit must keep offering it,
    // even when the axes above disagree with how it was added.
    if (!units.contains(_unit)) units.insert(0, _unit);
    return units;
  }

  String _unitLabel(BuildContext context, String unit) =>
      logTrayUnitLabel(context, unit, widget.item.meal);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final fieldBorder = OutlineInputBorder(
      borderRadius: Dimens.borderRadiusS,
      borderSide: BorderSide(color: palette.border, width: Dimens.hairline),
    );
    final units = _units(widget.item.meal);
    final typed = _typedAmount;
    final kcal = typed == null
        ? null
        : kcalForQuantity(typed, _unit, widget.item.meal);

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
            Text(
              widget.item.meal.name ?? '?',
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: Dimens.spacing16),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _amountController,
                    autofocus: true,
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
                      labelText: S.of(context).quantityLabel,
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
                      labelText: S.of(context).recipeIngredientUnitLabel,
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                    ),
                    items: [
                      for (final unit in units)
                        DropdownMenuItem(
                          value: unit,
                          child: Text(
                            _unitLabel(context, unit),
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
                logTrayKcalLabel(context, kcal),
                style: textTheme.bodyMedium?.copyWith(
                  color: palette.textMuted,
                ),
              ),
            ],
            const SizedBox(height: Dimens.spacing24),
            SizedBox(
              width: double.infinity,
              child: Semantics(
                identifier: 'log-tray-quantity-save',
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: Dimens.spacing16,
                    ),
                    shape: Dimens.shapeM,
                  ),
                  // Nothing to save while the field is empty or invalid; the
                  // button says so by being off rather than closing and
                  // leaving the row as it was.
                  onPressed: typed == null ? null : _onConfirm,
                  child: Text(S.of(context).addLabel),
                ),
              ),
            ),
            const SizedBox(height: Dimens.spacing8),
          ],
        ),
      ),
    );
  }

  void _onConfirm() {
    final typed = _typedAmount;
    if (typed == null) return;
    Navigator.of(context).pop(
      LogTrayQuantityEdit(
        amount: convertQuantityToBaseUnit(typed, _unit, widget.item.meal),
        amountLabel: logTrayAmountLabel(
          context,
          typed,
          _unit,
          widget.item.meal,
        ),
      ),
    );
  }
}

/// The same trimming the tray's own labels use, so a round-tripped amount
/// reads identically before and after the edit.
String _formatQuantity(double value) {
  final rounded = (value * 100).round() / 100;
  return rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toString();
}
