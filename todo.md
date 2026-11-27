# TODO — personal fork roadmap

Working file, gitignored. The finished stages were cleared out once their
tests, goldens and commits were in place; each one's reasoning lives in its
commit message, which is where to read it (the plan was never the source of
truth — the code is).

Shipped and closed: the micronutrient toggle fix, local data hygiene (Quick
Add dedupe, inflection matching, save-to-library), Supabase removal with Hive
compatibility kept, the bundled base-food table and its search/AI wiring, the
read-only facts line in Settings, the correction overlay with per-row photos,
export/import and Reset, and the AI "Remove key" vs "Remove server" split.

---

## UI/UX improvement plan (prioritized)

Ordered by **severity × daily user impact × low cross-file churn**. Every item
ships as its own atomic commit with a non-vacuous test and (for visual changes)
golden screenshots at `1.0×` and `2.0×` text scale.

### 1. Layout overflows & truncated app bars (`390×844 dp`, `1.0×` font)

- [ ] **1.1. Fix `FastingHomeChip` right overflow (`+122 px` in `ru`)**
  - **Where:** `lib/features/home/presentation/widgets/fasting_home_chip.dart:72-84`
  - **Problem:** `Row(mainAxisSize: MainAxisSize.min)` renders `Text(S.of(context).fastingHomeChipBody(remaining))` without `Flexible`. When a fasting session is active in Russian (`05:00 · осталось 10:59 · Цель 16ч`), the row overflows the right edge by `122 px` and clips mid-word (`…Цель 1`).
  - **Fix:** Wrap the label in `Flexible` with `maxLines: 1, overflow: TextOverflow.ellipsis` (or `AutoSizeText(maxLines: 1, minFontSize: 11)`). Verify with a golden across `ru` / `de` at `1.0×` and `2.0×`.

- [ ] **1.2. Fix `BottomAppBar` `1.0 px` bottom overflow & centre `+` clearance**
  - **Where:** `lib/core/presentation/main_screen.dart:153, 263-279`
  - **Problem:** `_NavItem` stacks `Padding(vertical: 8)` + `Icon(size: 26)` + `SizedBox(height: 3)` + `Text(labelSmall)` inside `BottomAppBar(height: 78)`, throwing `RenderFlex overflowed by 1.00 pixels on the bottom` on every main tab. At larger text scales labels have no line cap; the docked `FloatingActionButton` (`centerDocked`) also overlaps scrolled content near the bottom edge in Diary.
  - **Fix:** Tighten `_NavItem` vertical padding (`8 → 6`, gap `3 → 2`) and bound the label (`AutoSizeText` / `maxLines: 1, overflow: TextOverflow.ellipsis`), and verify bottom scroll clearance on Home, Diary, Trends, and Profile so scrolled cards clear the docked `+` FAB.

- [ ] **1.3. Stop `AddMealScreen` AppBar truncating `"Завтрак"` → `"Завт…"`**
  - **Where:** `lib/features/add_meal/presentation/add_meal_screen.dart:173-209`
  - **Problem:** `TextButton("Быстрое добавление")` + `IconButton(Icons.add_circle_outline)` in `AppBar.actions` consume most of a `390 dp` toolbar even at `1.0×` font scale, crushing `"Завтрак"` to `"Завт…"` and `"Перекус"` to `"Пере…"`. In addition, the bare `⊕` icon gives no clue how it differs from `"Быстрое добавление"` (library custom product vs one-off macro entry).
  - **Fix:** Give the meal-type title room (`AutoSizeText(maxLines: 1, minFontSize: 15)`) and compact/clarify the two actions (e.g. compact icon+short-chip or moving custom-product creation / quick-add into clearly labelled controls with tooltips while keeping semantics IDs `add-meal-quick-add` and `add-meal-custom-add`).

---

### 2. `EditMealScreen` form integrity across `builtin` / `off` / `custom`

- [ ] **2.1. Separate `builtin`, `off`, and `custom` modes cleanly in `EditMealScreen`**
  - **Where:** `lib/features/edit_meal/presentation/edit_meal_screen.dart:283-325, 382-398, 444, 480-515, 667, 748, 897-940, 1246-1315`
  - **Problems found:**
    1. **Wrong "per serving" labels on base foods:** `Simple / Advanced` toggle is only shown for `MealSourceEntity.custom` (`line 444`), yet `isSimple` (`_formMode == CustomMealFormMode.simple`) defaults to `true` (`line 382`). Editing a `builtin` food therefore labels kcal and macros as `"ккал в одной порции"` / `"g в одной порции"` even though base rows are strictly **per 100 g**.
    2. **Hidden micronutrients on OFF edits:** For `MealSourceEntity.off`, hidden `isSimple == true` suppresses all 10 micronutrient inputs (`line 667`) and omits them from `createNewMealEntity` (`lines 924-940`).
    3. **Dead controls on `builtin` rows:** `_brandsTextController`, `_barcodeTextController` (with active camera scanner), and `_SaveForLaterField` (`"Сохранить на будущее"`, `line 748`) are rendered for `builtin` rows, and `_saveBundledOverride` (`lines 1273-1315`) silently discards every one of them (violates the no-dead-controls rule).
    4. **`Reset` (`bundled-row-reset`) shown when nothing is overridden & leaves stale text:** Shown unconditionally for `builtin` (`line 301`, contradicting the comment on `line 300`), and tapping it deletes the Hive record without resetting `_nameTextController` / `_kcalTextController` / macro controllers back to the shipped values on screen.
    5. **Broken AppBar title & wrong title on new product:** With `Сбросить` + `Сохранить` in `actions`, `"Изменить приём пищи"` breaks mid-syllable (`"Изм / ен..."`); creating a blank `MealEntity.empty()` also titles the screen `"Изменить приём пищи"` instead of a "new product" title.
  - **Fix:**
    - For `MealSourceEntity.builtin`: render a dedicated per-100g override form (name, photo, kcal + macros with localized `на 100 г` helper; hide brands, barcode, mode toggle, and "Save for later"). Show `bundled-row-reset` only when `overrideFor(builtinId) != null`, move or size it so the AppBar title never breaks mid-word, and on Reset restore all controllers from the un-overridden shipped row.
    - For `MealSourceEntity.off`: force `CustomMealFormMode.advanced` so base quantity and micronutrients stay visible and preserved.
    - Use a distinct localized title when creating a new custom food (`MealEntity.empty()`) vs editing an existing one, rendered single-line with `AutoSizeText`.

---

### 3. `MealDetailScreen`: local photos, empty-photo layout & quick gram presets

- [ ] **3.1. Render `meal.localImagePath` in `MealDetailScreen` and `ImageFullScreen`**
  - **Where:** `lib/features/meal_detail/meal_detail_screen.dart:401-428`, `lib/core/presentation/widgets/image_full_screen.dart`
  - **Problem:** `MealDetailScreen` only passes `meal.mainImageUrl ?? ""` to `CachedNetworkImage` and never checks `meal.localImagePath`. When a user attaches a photo to a custom food or a corrected bundled row and saves, `MealDetailScreen` still shows the grey `MealPlaceholder()` fork-and-knife icon, and tapping it pushes `ImageFullScreen("")`.
  - **Fix:** Match `MealItemCard._buildThumbnail` priority: render `meal.localImagePath` first (resolved via `UserImageStorage`), then `meal.mainImageUrl`, and support local file paths in `ImageFullScreen`.

- [ ] **3.2. Collapse the `250×250` placeholder box when a food has no photo**
  - **Where:** `lib/features/meal_detail/meal_detail_screen.dart:401-428`
  - **Problem:** All 6,169 bundled foods (until photographed by the user) and photo-less custom foods render a `250×250` grey placeholder square that pushes `132 ккал / 100 г`, macro totals, and the nutriments table down underneath the pinned `MealDetailBottomSheet` (`132 ккал` is sliced in half on a `390×844` screen).
  - **Fix:** When both `meal.localImagePath` and `meal.mainImageUrl` are null/empty, omit the `250×250` hero box so calories, macros, and the nutrition table sit cleanly above the fold on first paint.

- [ ] **3.3. Add quick gram/ml preset chips on `MealDetailBottomSheet`**
  - **Where:** `lib/features/meal_detail/util/quick_serving_option.dart`, `lib/features/meal_detail/presentation/widgets/meal_detail_bottom_sheet.dart`
  - **Problem:** Weight/volume foods without a package serving only offer a single `100 г` chip, forcing keyboard entry for everyday portions (`50 г`, `150 г`, `200 г`, `250 г`).
  - **Fix:** When a food has no custom serving (or alongside its serving chip), offer common quick-tap presets (`50`, `100`, `150`, `200`, `250` g/ml in metric; `1`, `2`, `4`, `8` oz/fl oz in imperial) that update the quantity and live kcal banner in one tap.

---

### 4. Food cards (`MealItemCard`): show kcal + БЖУ in search/lists & fix emoji

- [ ] **4.1. Surface calories and compact macros on `MealItemCard`**
  - **Where:** `lib/features/add_meal/presentation/widgets/meal_item_card.dart:192-238`
  - **Problem:** Search, Recent, and Favourites cards show zero nutritional numbers — only the source chip (`Базовые продукты` / `Своё` / `Open Food Facts`) and `100 г` (Recent custom items show only `Своё`). Searching `"греч"` displays four cards all reading `"100 г"`, hiding the difference between dry flakes (`330 ккал`) and boiled buckwheat (`110 ккал`) until the user opens each detail screen or adds items to `LogTray`.
  - **Fix:** Render localized energy (respecting `EnergyUnitProvider` kcal/kJ) and compact БЖУ per base/serving on `MealItemCard` (e.g. `330 ккал · Б 9 · Ж 2.4 · У 67` alongside `100 г` and the source chip), keeping the `Wrap` non-truncation layout intact at `1.0×` and `2.0×` across all 5 locales.

- [ ] **4.2. Make `resolveFoodEmoji` work for bundled foods and non-English locales**
  - **Where:** `lib/features/add_meal/util/food_emoji_resolver.dart:17-35`, `lib/features/add_meal/presentation/widgets/meal_item_card.dart:56-62`
  - **Problem:** `resolveFoodEmoji(mealEntity.name)` splits on `','` and looks up English USDA head nouns (`milk`, `buckwheat`, `apple`). In `ru`/`de`/`es`/`zh`, `mealEntity.name` is localized, so 100 % of the 6,169 bundled rows fall back to the generic `🍴` icon; even in `en`, natural multi-word names (`"Buckwheat flakes"`, `"Boiled green buckwheat"`) miss exact-head lookup.
  - **Fix:** Match against canonical English tokens / `builtin:<slug>` stems (as fallback when `mealEntity.name` doesn't hit directly) and support word-token matching on curated food nouns without false positives on branded OFF items.

---

### 5. Localization, units (`'g'` → `gramUnit`), validation messages & Russian polish

- [ ] **5.1. Localize the selected-day header date in Diary**
  - **Where:** `lib/features/diary/presentation/widgets/day_info_widget.dart:213`
  - **Problem:** `DateFormat.yMMMMEEEEd().format(widget.selectedDay)` omits the locale argument, rendering `"Thursday, November 26, 2026"` inside Russian/German/Spanish/Chinese UI.
  - **Fix:** Pass `Localizations.localeOf(context).toString()` (matching `weight_history_screen.dart` and `health_sync_screen.dart`).

- [ ] **5.2. Replace hardcoded Latin `'g'` / `'mg'` / `'µg'` with localized ARB units**
  - **Where:**
    - `lib/features/home/presentation/widgets/dashboard_widget.dart:318` (`'${intake.toInt()}/${goal.toInt()} g'`)
    - `lib/core/presentation/widgets/macro_nutriments_widget.dart:123` (`'... g'`)
    - `lib/features/meal_detail/presentation/widgets/meal_detail_macro_nutrients.dart:39` (`'${value!.roundToPrecision(1)} g'`)
    - `lib/features/meal_detail/presentation/widgets/meal_detail_nutriments_table.dart:70, 114, 125, 130, 136, 142, 147, 188, 194, 200` (`_formatValue(..., 'g')` — also add a space so `'25.0g'` becomes `'25.0 г'`)
    - `lib/features/trends/presentation/trends_page.dart:709, 747`
    - `lib/features/edit_meal/presentation/edit_meal_screen.dart:397, 680, 687, 694`
    - `lib/features/recipes/presentation/widgets/recipe_nutrition_summary.dart:67, 75, 83, 94-96`
    - `lib/features/onboarding/presentation/widgets/onboarding_overview_page_body.dart:175`
    - `lib/features/settings/presentation/widgets/kcal_goal_info_screen.dart:455, 460, 465, 485`
  - **Problem:** `intl_ru.arb` already defines `"gramUnit": "г"`, `"milligramUnit": "мг"`, `"microgramUnit": "мкг"`, yet hardcoded Latin strings mix `"На 100 г/мл"` with `"25.0g"` and `"402/495 g"` on the same screen.
  - **Fix:** Read `s.gramUnit` / `s.milligramUnit` / `s.microgramUnit` everywhere.

- [ ] **5.3. Localize hardcoded English validation `SnackBar`s & polish meal-header kcal / Russian plurals**
  - **Where:**
    - `lib/features/edit_meal/presentation/edit_meal_screen.dart:971, 987, 999` (3 hardcoded English validation `SnackBar` strings: macro > baseQty, total macros > baseQty, kcal > 9 × baseQty)
    - `lib/features/home/presentation/widgets/intake_vertical_list.dart:138-145` (`diaryMealKcalConsumedOfTarget` renders bare `"526 / 825"` with no `ккал` / `кДж` unit when a meal target is set)
    - `lib/l10n/intl_ru.arb` (`"ингредиент(ов)"` on Recipes cards, `"элемент(ов) · 0 B"` on Settings → Clear cache)
  - **Fix:** Add localized validation keys to all 5 ARBs, append the active energy unit to `diaryMealKcalConsumedOfTarget` (or pass `EnergyDisplay.formatWithUnit` for the target), and convert parenthetical Russian `(ов)` strings to proper ICU plurals (`one`/`few`/`many`/`other`).

---

### 6. Logged-intake editing sheet & Home/Diary action consistency

- [ ] **6.1. Upgrade `EditDialog` into a live-preview portion bottom sheet**
  - **Where:** `lib/core/presentation/widgets/edit_dialog.dart`, callers in `lib/features/home/home_page.dart` and `lib/features/diary/presentation/widgets/day_info_widget.dart`
  - **Problem:** Tapping a logged `IntakeCard` opens a bare `AlertDialog` titled `"Изменить запись"` with a single `toStringAsFixed(2)` field (`"127.00"`), no food title, no unit/serving switcher, no quick preset chips, no live kcal/macro preview, and no way to open `MealDetailScreen`.
  - **Fix:** Replace with a bottom sheet consistent with `LogTrayQuantitySheet`: displays the food's name, clean number formatting (`127` instead of `127.00`), unit/serving selector, quick gram presets, live recalculated kcal + БЖУ, and an action to view/edit the underlying food details.

- [ ] **6.2. Unify `IntakeCard` `⋮` actions across Home and Diary**
  - **Where:** `lib/core/presentation/widgets/intake_card.dart:138-163`, `lib/features/home/presentation/widgets/intake_vertical_list.dart`
  - **Problem:** Long-press behaves differently on three surfaces (Home = hidden drag-and-drop; Diary today = delete dialog; Diary other day = copy-or-delete dialog), while the visible `⋮` button on every `IntakeCard` contains only one item (`"Поделиться продуктом"`).
  - **Fix:** Put the full, predictable action set inside `IntakeCard`'s `⋮` menu (*Edit amount*, *Move / Copy to another meal…*, *View food*, *Share*, *Delete*, plus *Save to library* when eligible), while keeping drag-and-drop on Home intact.

---

### 7. `AddMealScreen` scroll ergonomics, `LogTray` affordances, launch speed & dead assets

- [ ] **7.1. Scrollable `AddMealScreen` header, explicit `LogTray` portion pill & chip strip polish**
  - **Where:** `lib/features/add_meal/presentation/add_meal_screen.dart:210-290`, `lib/features/add_meal/presentation/widgets/log_tray_widgets.dart`
  - **Problems:**
    1. Search bar + 3 method tiles + expanded `LogTrayList` + source chips sit above `Expanded(results)`, and `LogTrayLogButton` sits below — with 2 items in `LogTray`, only ~1–1.5 result cards fit on a `844 dp` screen.
    2. `LogTray` rows (`100 г · 330 ккал`) have no visual pill/edit affordance indicating that tapping edits the portion.
    3. The horizontal chip strip clips `"Продукты"` mid-word on the right without a scroll cue, and mixes empty-query tabs (`Недавние`, `Избранное`) with search-source filters (`Все`, `Свои продукты`, `Рецепты`, `Базовые продукты`).
  - **Fix:** Collapse/scroll method tiles when browsing search results (and/or allow collapsing `LogTrayList` to a compact summary header), style the portion in `LogTray` rows as a distinct interactive pill (`100 г ✎`), add a subtle edge fade on the horizontal chip strip, and tailor visible chips to empty-query vs active-query state.

- [ ] **7.2. Remove artificial `2.05 s` splash delay, theme splash logo & drop `3.0 MB` of dead `Poppins` fonts**
  - **Where:** `lib/core/presentation/splash_screen.dart:27-60`, `lib/core/styles/fonts.dart`, `pubspec.yaml:154-181`, `fonts/Poppins-*.ttf`
  - **Problems:**
    1. Hive and `initLocator()` already finish in `main()` before `runApp()`, yet `SplashScreen` holds every cold launch for `350 ms + 1700 ms = 2,050 ms` (`600 ms` even with OS `disableAnimations`), painting hardcoded neon-green `#1FD655` SVG rings that clash with `AppPalette`'s `#0E7A4B` and user accent colors.
    2. `lib/core/styles/app_theme.dart:10` uses `Nunito` everywhere; `lib/core/styles/fonts.dart` has zero imports across `lib/`, yet 18 Latin-only `fonts/Poppins-*.ttf` files (`3.0 MB`) are still bundled into every APK.
  - **Fix:** Route initialized users straight to `MainScreen` (or cap transition to ≤250 ms, zero delay under `disableAnimations`) using `Theme.of(context).colorScheme.primary` for the logo rings; delete `lib/core/styles/fonts.dart`, `fonts/Poppins-*.ttf`, and the `Poppins` block in `pubspec.yaml`.

---

## Open (non-UI / infrastructure)

- **40 test files call `Hive.init('.')`** and leave `*.hive`/`*.lock` in the
  repo root after every `flutter test`. Pre-existing (upstream `4e998f01`,
  `a0399339`), gitignored, so it never shows up in a diff — it just makes the
  checkout dirty. The correct pattern already exists in
  `library_exchange_test.dart` (temp dir + `addTearDown`); 21 files use it.
  Cleaning up the rest is its own change, not a drive-by.
- **Nothing has been verified on a device.** No adb, no emulator (user is not
  in `kvm`). Behaviour is covered by unit and golden tests only. Worth a
  hands-on pass: base-food chip filtering, correcting a row and attaching a
  photo, Reset, the Settings counts, export/import round trip, and the
  own-server "Remove server" path.
- **No release signing.** The keystore this checkout lacks; `--profile` on one
  ABI is the sideload path (`docs` note is in the commit that added the build
  recipe). A `full`-flavor release APK shares the official applicationId under
  another signature, so Android refuses to update over it.

## Recorded limits — deliberate, do not "fix" by surprise

- **`validate.dart` never opens Hive**, so a correction pointing at a row the
  rebuilt table dropped is invisible to it. Stored inert, and the app ignores
  it. Reporting orphans needs a Hive reader, which that tool deliberately is
  not.
- **Marking each changed field while editing a base row was dropped**, and the
  `bundledOverrideAdjusted` key deleted from all five ARBs rather than left
  generated and unread. A control that changes nothing is worse than none.
- **One-shot table generators are gone** (`crawl`/`details`/`translate`/
  `build`). They needed the network and a gitignored `.cache/`, so they never
  worked on a fresh clone; recoverable from `424bc5a1`. `validate.dart` and
  `checks.dart` remain and work from the shipped JSON.

## House rules

- One logical change per commit, conventional-commit subject in English, no
  agent named in the trailer.
- Every UI change gets a golden before it is called done. The chip that
  truncated to "Grundnah" passed its widget tests.
- **Prove a new test non-vacuous** — break the thing it guards and watch it go
  red. Prove it again after any later refactor of that guard.
- **A test that asserts a key is present does not prove the value is right.**
  A five-locale test passed while a copied Russian name sat in `de`; assert
  the script, not the key.
- Generated files (`*.g.dart`, `lib/generated/`) are never hand-edited.
- `lib/l10n/intl_<code>.arb` may be hand-edited on this fork — by targeted
  text insertion, never a JSON round-trip, and never sent upstream.
- **A `rm *.ext` in the repo root hits tracked files too.** `pubspec.lock` was
  deleted this way and restored from git; exclude known-tracked names.
- **`dart format` drift is not this fork's work.** Revert hunks the change did
  not need, and re-apply your own edit to the clean file rather than
  `git checkout` over it.
- `lens_diagnostics`' session cache goes stale and repeats findings that
  `flutter analyze` refutes; it has claimed a generated getter was undefined
  while it sat in `lib/generated/l10n.dart`. Trust the compiler.
