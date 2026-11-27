import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';

/// The two micronutrient settings must compose, not compete.
///
/// Settings carries a master switch ("show micronutrients") and, below it, a
/// per-nutrient list ("which nutrients to show"). Before this test existed the
/// list was read in exactly one widget — the Diary panel — while the master
/// switch gated three others. Turning Calcium off hid it from the diary and
/// left it in the meal editor, the detail table and the goal screen; turning
/// the master switch off left the whole per-nutrient list reachable and the
/// editor asking for fibre anyway.
void main() {
  ConfigEntity config({
    required bool showMicronutrients,
    Map<String, bool> visibility = const <String, bool>{},
  }) =>
      ConfigEntity(
        true,
        true,
        false,
        AppThemeEntity.system,
        showMicronutrients: showMicronutrients,
        nutrientPanelVisibility: visibility,
      );

  group('a nutrient is visible only when both settings allow it', () {
    test('master off hides everything, whatever the per-nutrient map says',
        () {
      final subject = config(
        showMicronutrients: false,
        // An explicit override is still a request, not a permission: the
        // master switch is off, so nothing shows.
        visibility: {NutrientPanelKeys.calcium: true},
      );

      expect(subject.isNutrientShown(NutrientPanelKeys.calcium), isFalse);
      expect(subject.isNutrientShown(NutrientPanelKeys.fiber), isFalse);
    });

    test('master on with no overrides shows every nutrient', () {
      final subject = config(showMicronutrients: true);

      for (final key in NutrientPanelKeys.all) {
        expect(subject.isNutrientShown(key), isTrue, reason: key);
      }
    });

    test('master on honours a per-nutrient hide', () {
      final subject = config(
        showMicronutrients: true,
        visibility: {NutrientPanelKeys.calcium: false},
      );

      expect(subject.isNutrientShown(NutrientPanelKeys.calcium), isFalse);
      expect(subject.isNutrientShown(NutrientPanelKeys.fiber), isTrue);
    });

    test('turning the master off and on again keeps the selection', () {
      final hidden = config(
        showMicronutrients: false,
        visibility: {NutrientPanelKeys.calcium: false},
      );
      expect(hidden.isNutrientShown(NutrientPanelKeys.calcium), isFalse);

      // Same stored map, master flipped back on: the calcium row the user
      // hid must stay hidden rather than reappear because the master switch
      // was toggled in between.
      final restored = config(
        showMicronutrients: true,
        visibility: {NutrientPanelKeys.calcium: false},
      );
      expect(restored.isNutrientShown(NutrientPanelKeys.calcium), isFalse);
      expect(restored.isNutrientShown(NutrientPanelKeys.fiber), isTrue);
    });
  });

  group('isNutrientVisible stays the per-nutrient question alone', () {
    // The Diary panel already filters on the map by itself and is handed the
    // rows only when the master switch is on. Keeping the two questions
    // separate means that widget did not have to change.
    test('ignores the master switch', () {
      final subject = config(
        showMicronutrients: false,
        visibility: {NutrientPanelKeys.calcium: false},
      );

      expect(subject.isNutrientVisible(NutrientPanelKeys.calcium), isFalse);
      expect(subject.isNutrientVisible(NutrientPanelKeys.fiber), isTrue);
    });
  });
}
