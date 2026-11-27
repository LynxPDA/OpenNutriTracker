import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/food_source_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/off_const.dart';
import 'package:opennutritracker/core/utils/safe_url_launcher.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// Settings → Food sources: which tiers the search draws from.
///
/// The list is [FoodSourceEntity.all] — own products, recipes, the diary, the
/// bundled table and Open Food Facts — with a switch each. Every switch on
/// this screen filters a tier the app actually searches; a switch that
/// changes nothing is the fault this screen replaced.
///
/// State lives in `ConfigEntity.foodSourceToggles` (Hive field 31). A
/// source absent from the map reads as enabled, so an install that never
/// opened this screen searches everything.
class FoodSourcesScreen extends StatefulWidget {
  const FoodSourcesScreen({super.key});

  @override
  State<FoodSourcesScreen> createState() => _FoodSourcesScreenState();
}

class _FoodSourcesScreenState extends State<FoodSourcesScreen> {
  Map<String, bool> _toggles = <String, bool>{};
  bool _loading = true;

  /// How many rows the offline table holds, or null before it has loaded.
  /// Shown as the Base foods row's facts line: the count is the one thing
  /// about that source the user can act on.
  int? _bundledRowCount;

  @override
  void initState() {
    super.initState();
    _loadToggles();
  }

  Future<void> _loadToggles() async {
    final config = await locator<GetConfigUsecase>().getConfig();
    final table = locator<BundledFoodDataSource>();
    if (!table.isLoaded) await table.load();
    if (!mounted) return;
    setState(() {
      _toggles = Map<String, bool>.from(config.foodSourceToggles);
      _bundledRowCount = table.rowCount;
      _loading = false;
    });
  }

  Future<void> _toggle(FoodSourceEntity source, bool enabled) async {
    setState(() => _toggles[source.code] = enabled);
    await locator<AddConfigUsecase>().setConfigFoodSourceToggles(_toggles);
  }

  /// Opens the source's public website in the in-app browser (Custom Tabs /
  /// SFSafariViewController) so the user stays inside the app.
  Future<void> _openSourceInfo(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final errorText = S.of(context).errorOpeningBrowser;
    if (await tryLaunchExternalUrl(url, mode: LaunchMode.inAppBrowserView)) {
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(errorText)));
  }

  Widget _infoButton(String url) => IconButton(
    icon: const Icon(Icons.info_outline_rounded),
    onPressed: () => _openSourceInfo(url),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    return Scaffold(
      appBar: AppBar(title: Text(s.settingsFoodSourcesLabel)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Dimens.spacing16,
                    vertical: Dimens.spacing8,
                  ),
                  child: Text(
                    s.foodSourcesHelpText,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                ),
                // Every tier, Open Food Facts included. The scanner asks for
                // a named product, not for search results, and ignores this
                // switch (see `SearchProductByBarcodeUseCase`), so a row here
                // controls search alone and cannot strand the barcode path.
                for (final source in FoodSourceEntity.all)
                  Semantics(
                    identifier: 'food-source-${source.code.replaceAll('_', '-')}',
                    child: SwitchListTile(
                      title: Text(_label(s, source)),
                      subtitle: Text(_subtitle(s, source)),
                      value: _toggles[source.code] ?? true,
                      onChanged: (value) => _toggle(source, value),
                      secondary: source.infoUrl == null
                          ? null
                          : _infoButton(source.infoUrl!),
                    ),
                  ),
                // No fixed Open Food Facts row below the list: it is one of
                // the switches above, and a second row for the same source
                // said the opposite of the first.
              ],
            ),
    );
  }

  /// A source's name.
  ///
  /// The tier names reuse the app's existing labels rather than inventing a
  /// second wording for the same thing: "Products" is what the search chip
  /// already says for Open Food Facts, so the user's own products are *My
  /// products*, the phrasing the save action already uses
  /// (`saveIntakeToLibraryLabel`).
  String _label(S s, FoodSourceEntity source) => switch (source) {
    FoodSourceEntity.ownProducts => s.saveIntakeToLibraryLabel,
    FoodSourceEntity.recipes => s.recipesLabel,
    FoodSourceEntity.diary => s.diaryLabel,
    FoodSourceEntity.bundled => s.foodSourceBundledLabel,
    FoodSourceEntity.off => OFFConst.offSourceName,
  };

  /// The row's second line: a description, or for the bundled table the
  /// count of rows it actually holds.
  String _subtitle(S s, FoodSourceEntity source) {
    if (source == FoodSourceEntity.bundled && _bundledRowCount != null) {
      return s.foodSourceBundledRowCount(_bundledRowCount!);
    }
    return _description(s, source);
  }

  String _description(S s, FoodSourceEntity source) => switch (source) {
    FoodSourceEntity.ownProducts => s.foodSourceOwnProductsDescription,
    FoodSourceEntity.recipes => s.foodSourceRecipesDescription,
    FoodSourceEntity.diary => s.foodSourceDiaryDescription,
    FoodSourceEntity.bundled => s.foodSourceBundledDescription,
    FoodSourceEntity.off => s.foodSourceOffDescription,
  };
}
