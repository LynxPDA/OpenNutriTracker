import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/features/add_meal/data/dto/fdc/fdc_const.dart';
import 'package:opennutritracker/features/add_meal/data/dto/fdc/fdc_food_nutriment_dto.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_nutriments_dto.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

FDCFoodNutrimentDTO _fdc(int id, double amount) =>
    FDCFoodNutrimentDTO(nutrientId: id, amount: amount);

void main() {
  group('MealNutrimentsEntity.fromFDCNutriments', () {
    test('maps core macros correctly', () {
      final entity = MealNutrimentsEntity.fromFDCNutriments([
        _fdc(FDCConst.fdcTotalKcalId, 250),
        _fdc(FDCConst.fdcTotalCarbsId, 30),
        _fdc(FDCConst.fdcTotalFatId, 10),
        _fdc(FDCConst.fdcTotalProteinsId, 15),
        _fdc(FDCConst.fdcTotalSugarId, 5),
        _fdc(FDCConst.fdcTotalSaturatedFatId, 3),
        _fdc(FDCConst.fdcTotalDietaryFiberId, 2),
      ]);

      expect(entity.energyKcal100, 250);
      expect(entity.carbohydrates100, 30);
      expect(entity.fat100, 10);
      expect(entity.proteins100, 15);
    });

    test('energy ids match the FDC nutrient ids, not the numbers', () {
      // Regression for #252: the Atwater energy constants must be the FDC
      // nutrient *ids* (2047/2048), not the numbers (957/958). Foundation
      // foods such as "Potatoes, russet, without skin, raw" (FDC 2346401)
      // carry only Atwater energy, so keying on the numbers left them with no
      // kcal and they were rejected as "missing required kcal".
      expect(FDCConst.fdcKcalAtwaterGeneralId, 2047);
      expect(FDCConst.fdcKcalAtwaterSpecificId, 2048);
      expect(FDCConst.fdcTotalKcalId, 1008);
    });

    test('energy prefers Atwater Specific over General and total', () {
      // Atwater Specific is the most precise FDC energy value; when present it
      // should be used in preference to General or the raw total.
      final entity = MealNutrimentsEntity.fromFDCNutriments([
        _fdc(FDCConst.fdcTotalKcalId, 250),
        _fdc(FDCConst.fdcKcalAtwaterGeneralId, 180),
        _fdc(FDCConst.fdcKcalAtwaterSpecificId, 170),
      ]);
      expect(entity.energyKcal100, 170);
    });

    test('energy falls back to Atwater General when Specific absent', () {
      final entity = MealNutrimentsEntity.fromFDCNutriments([
        _fdc(FDCConst.fdcTotalKcalId, 250),
        _fdc(FDCConst.fdcKcalAtwaterGeneralId, 180),
      ]);
      expect(entity.energyKcal100, 180);
    });

    test('energy falls back to total kcal when no Atwater values present', () {
      final entity = MealNutrimentsEntity.fromFDCNutriments([
        _fdc(FDCConst.fdcTotalKcalId, 250),
      ]);
      expect(entity.energyKcal100, 250);
    });
  });

  group('MealNutrimentsEntity.fromOffNutriments', () {
    OFFProductNutrimentsDTO buildDto({
      dynamic energyKcal,
      dynamic carbs,
      dynamic fat,
      dynamic proteins,
      dynamic sugars,
      dynamic saturatedFat,
      dynamic fiber,
    }) =>
        OFFProductNutrimentsDTO(
          energy_kcal_100g: energyKcal,
          carbohydrates_100g: carbs,
          fat_100g: fat,
          proteins_100g: proteins,
          sugars_100g: sugars,
          saturated_fat_100g: saturatedFat,
          fiber_100g: fiber,
        );

    test('maps core macros correctly', () {
      final entity = MealNutrimentsEntity.fromOffNutriments(
        buildDto(
          energyKcal: 200.0,
          carbs: 25.0,
          fat: 8.0,
          proteins: 12.0,
          sugars: 4.0,
          saturatedFat: 2.5,
          fiber: 3.0,
        ),
      );

      expect(entity.energyKcal100, 200.0);
      expect(entity.carbohydrates100, 25.0);
      expect(entity.fat100, 8.0);
      expect(entity.proteins100, 12.0);
    });

    test('handles integer values from OFF (dynamic type)', () {
      final entity = MealNutrimentsEntity.fromOffNutriments(
        buildDto(
          energyKcal: 200,
          carbs: 25,
          fat: 8,
          proteins: 12,
        ),
      );

      expect(entity.energyKcal100, 200.0);
      expect(entity.carbohydrates100, 25.0);
      expect(entity.fat100, 8.0);
      expect(entity.proteins100, 12.0);
    });

    test('handles string values from OFF (dynamic type)', () {
      final entity = MealNutrimentsEntity.fromOffNutriments(
        buildDto(
          energyKcal: '200',
          carbs: '25',
          fat: '8',
          proteins: '12',
        ),
      );

      expect(entity.energyKcal100, 200.0);
      expect(entity.carbohydrates100, 25.0);
      expect(entity.fat100, 8.0);
      expect(entity.proteins100, 12.0);
    });

    test('reads energy in kilojoules when the kcal field is absent', () {
      // A product whose label states only kilojoules leaves
      // `energy-kcal_100g` unpopulated on Open Food Facts. Without this
      // fallback the food reads as having no energy at all, which is what
      // made it impossible to log.
      final entity = MealNutrimentsEntity.fromOffNutriments(
        OFFProductNutrimentsDTO(
          energy_kcal_100g: null,
          energy_kj_100g: 2252,
          carbohydrates_100g: 57.5,
          fat_100g: 30.9,
          proteins_100g: 6.3,
          sugars_100g: null,
          saturated_fat_100g: null,
          fiber_100g: null,
        ),
      );

      expect(entity.energyKcal100, closeTo(538.24, 0.01));
    });

    test('prefers the stated kcal over the kilojoule figure', () {
      // Both are present on most products. The stated one is what the label
      // carries, so it wins over a division that could disagree slightly.
      final entity = MealNutrimentsEntity.fromOffNutriments(
        OFFProductNutrimentsDTO(
          energy_kcal_100g: 539,
          energy_kj_100g: 2252,
          carbohydrates_100g: null,
          fat_100g: null,
          proteins_100g: null,
          sugars_100g: null,
          saturated_fat_100g: null,
          fiber_100g: null,
        ),
      );

      expect(entity.energyKcal100, 539);
    });

    test('returns empty entity when DTO is null', () {
      final entity = MealNutrimentsEntity.fromOffNutriments(null);
      expect(entity.energyKcal100, isNull);
      expect(entity.carbohydrates100, isNull);
    });
  });

  group('MealNutrimentsEntity.fromMealNutrimentsDBO (#1254)', () {
    test('reads NaN and infinite values back as null', () {
      // What a custom meal saved with a base quantity of 0 stored: every
      // typed 0 became NaN, every other value infinity.
      final entity = MealNutrimentsEntity.fromMealNutrimentsDBO(
        MealNutrimentsDBO(
          energyKcal100: double.nan,
          carbohydrates100: double.infinity,
          fat100: double.negativeInfinity,
          proteins100: double.nan,
          sugars100: double.nan,
          saturatedFat100: double.nan,
          fiber100: double.nan,
        ),
      );

      expect(entity.energyKcal100, isNull);
      expect(entity.carbohydrates100, isNull);
      expect(entity.fat100, isNull);
      expect(entity.proteins100, isNull);
      expect(entity.energyPerUnit, isNull);
    });

    test('keeps finite values, zero included', () {
      final entity = MealNutrimentsEntity.fromMealNutrimentsDBO(
        MealNutrimentsDBO(
          energyKcal100: 0,
          carbohydrates100: 30,
          fat100: 10,
          proteins100: 15,
          sugars100: null,
          saturatedFat100: null,
          fiber100: null,
        ),
      );

      expect(entity.energyKcal100, 0);
      expect(entity.carbohydrates100, 30);
      expect(entity.fat100, 10);
      expect(entity.proteins100, 15);
    });
  });
}
