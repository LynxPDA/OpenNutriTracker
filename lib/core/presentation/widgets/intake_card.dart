import 'dart:io';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_value_unit_text.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/diary_sort_type.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// A logged intake, rendered as a full-width row: a rounded thumbnail, the meal
/// name and amount, and the energy on the trailing edge. Replaces the old
/// 120x120 tile so a day's meals read as a clean scannable list.
class IntakeCard extends StatelessWidget {
  static const double thumbSize = 52;

  final IntakeEntity intake;
  final Function(BuildContext, IntakeEntity)? onItemLongPressed;
  final Function(BuildContext, IntakeEntity, bool)? onItemTapped;
  final VoidCallback? onShare;

  /// The actions the row can perform on the intake it shows. Each is optional:
  /// a card built without them (a drag feedback, a preview) gets no menu at
  /// all rather than one full of items that do nothing.
  final void Function(IntakeEntity)? onEditAmount;
  final void Function(IntakeEntity)? onViewFood;
  final void Function(IntakeEntity)? onMoveIntake;
  final void Function(IntakeEntity)? onDelete;
  final void Function(IntakeEntity)? onSaveToLibrary;
  final bool firstListElement;
  final bool usesImperialUnits;
  final DiarySortType? sortType;

  const IntakeCard({
    required super.key,
    required this.intake,
    this.onItemLongPressed,
    this.onItemTapped,
    this.onShare,
    this.onEditAmount,
    this.onViewFood,
    this.onMoveIntake,
    this.onDelete,
    this.onSaveToLibrary,
    required this.firstListElement,
    required this.usesImperialUnits,
    this.sortType,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(Dimens.radiusM);
    final s = S.of(context);
    final macro = switch (sortType) {
      DiarySortType.protein => (intake.totalProteinsGram, s.proteinLabel),
      DiarySortType.carbs => (intake.totalCarbsGram, s.carbsLabel),
      DiarySortType.fat => (intake.totalFatsGram, s.fatLabel),
      _ => null,
    };
    final macroValue = macro == null
        ? null
        : NumberFormat.decimalPatternDigits(
            locale: Localizations.localeOf(context).toString(),
            decimalDigits: 1,
          ).format(macro.$1);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing16,
        vertical: Dimens.spacing4,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onItemTapped != null
              ? () => onTappedItem(context, usesImperialUnits)
              : null,
          onLongPress: onItemLongPressed != null
              ? () => onLongPressedItem(context)
              : null,
          child: AppCard(
            borderRadius: Dimens.radiusM,
            padding: const EdgeInsets.all(Dimens.spacing12),
            child: Row(
              children: [
                _Thumbnail(intake: intake, palette: palette),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AutoSizeText(
                        intake.meal.name ?? "?",
                        style: textTheme.titleSmall?.copyWith(color: palette.textStrong),
                        maxLines: 1,
                        minFontSize: 11,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      MealValueUnitText(
                        value: intake.amount,
                        meal: intake.meal,
                        usesImperialUnits: usesImperialUnits,
                        textStyle: textTheme.bodySmall?.copyWith(color: palette.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Dimens.spacing8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (macro != null)
                        Text(
                          '$macroValue ${s.gramUnit} ${macro.$2}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelMedium?.copyWith(
                            color: palette.textStrong,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      Text(
                        EnergyDisplay.formatWithUnit(context, intake.totalKcal),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: macro == null
                            ? textTheme.labelMedium?.copyWith(
                                color: palette.textStrong,
                                fontWeight: FontWeight.w700,
                              )
                            : textTheme.bodySmall?.copyWith(
                                color: palette.textMuted,
                              ),
                      ),
                    ],
                  ),
                ),
                if (_hasMenu)
                  Semantics(
                    identifier: 'intake-item-menu',
                    container: true,
                    child: PopupMenuButton<_IntakeAction>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: palette.textMuted,
                      ),
                      shape: Dimens.shapeM,
                      onSelected: (action) => _run(action),
                      itemBuilder: (_) => [
                        if (onEditAmount != null)
                          _item(
                            _IntakeAction.editAmount,
                            s.editAmountLabel,
                            'intake-edit-amount',
                          ),
                        if (onMoveIntake != null)
                          _item(
                            _IntakeAction.moveIntake,
                            s.copyToAnotherMealLabel,
                            'intake-move',
                          ),
                        if (onViewFood != null)
                          _item(
                            _IntakeAction.viewFood,
                            s.viewFoodLabel,
                            'intake-view-food',
                          ),
                        if (onSaveToLibrary != null)
                          _item(
                            _IntakeAction.saveToLibrary,
                            s.saveIntakeToLibraryLabel,
                            'intake-save-to-library',
                          ),
                        if (onShare != null)
                          _item(
                            _IntakeAction.share,
                            s.shareFoodLabel,
                            'intake-share-food',
                          ),
                        if (onDelete != null)
                          _item(
                            _IntakeAction.delete,
                            s.deleteLabel,
                            'intake-delete',
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Whether anything can be done from the menu at all. A card with no
  /// callbacks is usually a picture of a card — the drag feedback — and an
  /// ellipsis on it would open onto nothing.
  bool get _hasMenu =>
      onEditAmount != null ||
      onMoveIntake != null ||
      onViewFood != null ||
      onSaveToLibrary != null ||
      onShare != null ||
      onDelete != null;

  PopupMenuItem<_IntakeAction> _item(
    _IntakeAction action,
    String label,
    String identifier,
  ) => PopupMenuItem<_IntakeAction>(
    value: action,
    child: Semantics(identifier: identifier, child: Text(label)),
  );

  void _run(_IntakeAction action) {
    switch (action) {
      case _IntakeAction.editAmount:
        onEditAmount?.call(intake);
      case _IntakeAction.moveIntake:
        onMoveIntake?.call(intake);
      case _IntakeAction.viewFood:
        onViewFood?.call(intake);
      case _IntakeAction.saveToLibrary:
        onSaveToLibrary?.call(intake);
      case _IntakeAction.share:
        onShare?.call();
      case _IntakeAction.delete:
        onDelete?.call(intake);
    }
  }

  void onLongPressedItem(BuildContext context) {
    onItemLongPressed?.call(context, intake);
  }

  void onTappedItem(BuildContext context, bool usesImperialUnits) {
    onItemTapped?.call(context, intake, usesImperialUnits);
  }
}

/// The leading thumbnail: a user photo, the remote OFF/FDC image, or a soft
/// fallback chip with a food icon — clipped to a rounded square.
class _Thumbnail extends StatelessWidget {
  final IntakeEntity intake;
  final AppPalette palette;

  const _Thumbnail({required this.intake, required this.palette});

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (intake.meal.localImagePath != null) {
      content = _LocalMealImage(relativePath: intake.meal.localImagePath!);
    } else if (intake.meal.mainImageUrl != null) {
      content = CachedNetworkImage(
        cacheManager: locator<CacheManager>(),
        imageUrl: intake.meal.mainImageUrl ?? "",
        fit: BoxFit.cover,
        errorWidget: (context, url, error) => _fallback(),
        placeholder: (context, url) => _fallback(),
      );
    } else {
      content = _fallback();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(Dimens.radiusS),
      child: SizedBox(
        width: IntakeCard.thumbSize,
        height: IntakeCard.thumbSize,
        child: content,
      ),
    );
  }

  Widget _fallback() => Container(
        color: palette.surfaceMuted,
        child: Icon(Icons.restaurant_rounded, color: palette.textMuted, size: 24),
      );
}

class _LocalMealImage extends StatelessWidget {
  final String relativePath;

  const _LocalMealImage({required this.relativePath});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: UserImageStorage.absolutePath(relativePath),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final file = File(snapshot.data!);
        if (!file.existsSync()) return const SizedBox.shrink();
        return Image.file(file, fit: BoxFit.cover);
      },
    );
  }
}

/// The menu on a logged entry, kept in one enum so the item builder and the
/// handler cannot drift apart.
enum _IntakeAction {
  editAmount,
  moveIntake,
  viewFood,
  saveToLibrary,
  share,
  delete,
}
