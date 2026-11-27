import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';

/// One tab of the bottom bar, and the numbers that keep it inside the bar.
///
/// The bar is a fixed 78 dp: `icon 26 + gap 2 + label + 6 dp padding top and
/// bottom` has to fit it. German "Ernährung" and Russian "Питание" run wider
/// than their English counterparts, so the label shrinks rather than wraps —
/// a wrapped label pushed the column 66 px past the bar at 2.0× and a single
/// pixel past it at 1.0×.
class MainNavItem extends StatelessWidget {
  final String id;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int index;
  final int selectedIndex;
  final AppPalette palette;
  final void Function(int) onTap;

  const MainNavItem({
    super.key,
    required this.id,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.index,
    required this.selectedIndex,
    required this.palette,
    required this.onTap,
  });

  /// Height the item is allowed to occupy inside [BottomAppBar].
  static const double iconSize = 26;

  /// Gap between the icon and its label.
  static const double iconLabelGap = 2;

  /// Vertical padding above the icon and below the label.
  static const double verticalPadding = 6;

  @override
  Widget build(BuildContext context) {
    final selected = index == selectedIndex;
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : palette.textMuted;
    return Expanded(
      child: Semantics(
        identifier: id,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onTap(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: verticalPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  color: color,
                  size: iconSize,
                ),
                const SizedBox(height: iconLabelGap),
                Flexible(
                  child: AutoSizeText(
                    label,
                    maxLines: 1,
                    minFontSize: 9,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
