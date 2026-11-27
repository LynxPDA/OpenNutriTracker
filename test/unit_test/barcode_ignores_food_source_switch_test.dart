import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/food_source_entity.dart';
import 'package:opennutritracker/core/domain/usecase/toggle_favourite_meal_usecase.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/scanner/domain/usecase/search_product_by_barcode_usecase.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';

/// Settings → Food sources switches the *search* tiers. A scan asks for one
/// named product, which is a different question — so switching Open Food
/// Facts off must not leave the scanner with nothing to answer.
void main() {
  late _FakeProducts repository;

  setUp(() => repository = _FakeProducts());

  SearchProductByBarcodeUseCase useCase() => SearchProductByBarcodeUseCase(
    repository,
    _FakeCustomMeals(),
    _FakeCache(),
    _FakeFavourites(),
  );

  test('a scan still asks Open Food Facts with the source switched off',
      () async {
    // The switch lives in ConfigEntity.foodSourceToggles, which this use case
    // never reads — the test exists so that a future "gate every OFF call"
    // refactor has to break it on purpose.
    final config = ConfigEntity(
      true,
      true,
      false,
      AppThemeEntity.system,
      foodSourceToggles: {FoodSourceEntity.off.code: false},
    );
    expect(config.isFoodSourceEnabled(FoodSourceEntity.off.code), isFalse);

    final meal = await useCase().searchProductByBarcode('4006381333931');

    expect(repository.barcodeCalls, 1);
    expect(meal.name, 'Scanned oats');
  });
}

class _FakeProducts implements ProductsRepository {
  int barcodeCalls = 0;

  @override
  Future<MealEntity> getOFFProductByBarcode(
    String barcode, {
    String? knownName,
  }) async {
    barcodeCalls++;
    return _meal('Scanned oats');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeCustomMeals implements CustomMealDataSource {
  @override
  List<MealDBO> getAllCustomMeals() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeCache implements RemoteSearchCacheDataSource {
  @override
  MealDBO? getDetailedByBarcode(String barcode) => null;

  @override
  Future<void> cache(MealDBO meal) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeFavourites implements ToggleFavouriteMealUsecase {
  @override
  Future<void> refreshDetailedSnapshot(MealEntity meal) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

MealEntity _meal(String name) => MealEntity(
  code: '4006381333931',
  name: name,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.off,
);
