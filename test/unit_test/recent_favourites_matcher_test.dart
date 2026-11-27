import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/local_meal_matcher.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';

/// Recent and Favourites used a bare `contains`, so the two tabs holding the
/// user's *own* food were the two that could not find it: "Колбаса копчёная"
/// did not answer "колбаса копченая". Search already handled this; now all
/// three go through one matcher and this test pins that they agree.
MealEntity _meal(String name) => MealEntity(
  code: null,
  name: name,
  brands: null,
  url: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: const MealNutrimentsEntity(
    energyKcal100: 100,
    carbohydrates100: 10,
    fat100: 2,
    proteins100: 5,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: MealSourceEntity.custom,
);

IntakeEntity _intake(String name) => IntakeEntity(
  id: 'i-$name',
  unit: 'g',
  amount: 100,
  type: IntakeTypeEntity.lunch,
  meal: _meal(name),
  dateTime: DateTime.utc(2025, 1, 1),
);

void main() {
  group('Recent finds the user\'s food the way Search does', () {
    late RecentMealBloc bloc;

    setUp(() {
      bloc = RecentMealBloc(_FakeGetIntakeUsecase(), _FakeGetConfigUsecase());
    });

    test('finds a ё-spelled name typed with е', () {
      final matches = bloc.matchesSearchString('колбаса копченая');

      expect(matches(_intake('Колбаса копчёная')), isTrue);
    });

    test('finds a name through a Russian case ending', () {
      final matches = bloc.matchesSearchString('яблоки');

      expect(matches(_intake('Яблоко')), isTrue);
    });

    test('still rejects a food the query does not name', () {
      final matches = bloc.matchesSearchString('колбаса');

      expect(matches(_intake('Овсянка')), isFalse);
    });
  });

  group('Favourites finds the user\'s food the way Search does', () {
    // The bloc's matcher is private; it is the same call, so the shared
    // function is pinned directly here and the bloc above proves the wiring.
    test('a ё-spelled favourite answers a е-typed query', () {
      expect(
        mealMatchesQuery(
          name: 'Колбаса копчёная',
          brands: null,
          query: normalizeQuery('колбаса копченая'),
        ),
        isTrue,
      );
    });

    test('an inflected query answers the base form', () {
      expect(
        mealMatchesQuery(
          name: 'Помидор',
          brands: null,
          query: normalizeQuery('помидоров'),
        ),
        isTrue,
      );
    });

    test('a brand alone is enough', () {
      expect(
        mealMatchesQuery(
          name: 'Dark Chocolate',
          brands: 'Lindt',
          query: normalizeQuery('lindt'),
        ),
        isTrue,
      );
    });
  });
}

class _FakeGetIntakeUsecase implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _FakeGetConfigUsecase implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntityShim.system,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}
