import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/fasting/data/data_source/fasting_data_source.dart';
import 'package:opennutritracker/features/fasting/data/repository/fasting_repository.dart';
import 'package:opennutritracker/features/fasting/domain/entity/fasting_session_entity.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/acknowledge_fasting_warning_usecase.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/cancel_fasting_usecase.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/complete_fasting_usecase.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/get_active_fasting_session_usecase.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/start_fasting_usecase.dart';
import 'package:opennutritracker/features/fasting/presentation/bloc/fasting_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/fasting_home_chip.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The fasting chip sits alone on a full-width row of the home surface, so
/// there is nothing beside it that could take the pressure off. Russian
/// "Голодание · осталось 10:59" is the longest of the shipped strings and it
/// ran 122 px past the right edge, clipping mid-word.
void main() {
  tearDown(() async => locator.reset());

  Future<void> pump(WidgetTester tester, String locale, {double scale = 1}) async {
    // Registered inside the test body, not in `setUp`: a bloc created there
    // lives outside the fake-async zone the widget's `FastingLoadRequested`
    // is dispatched into, so the event is queued against a zone that never
    // runs and the state stays `FastingInitial` forever.
    locator.registerSingleton<FastingBloc>(_blocWithActiveSession());
    // `find.bySemanticsIdentifier` reads the semantics tree, which is not
    // built unless something asks for it — without this the chip renders and
    // the finder still reports "0 widgets".
    // Disposed by the caller rather than through `addTearDown`: a handle
    // still open when the test ends is itself a failure, and `addTearDown`
    // runs after that check.
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1170, 2532); // 390x844 @ 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        locale: Locale(locale),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: FastingHomeChip()),
      ),
    );
    await tester.pumpAndSettle();
    handle.dispose();
  }

  for (final locale in const ['ru', 'de', 'es', 'zh', 'en']) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('the chip fits the row ($locale at ${scale}x)', (
        tester,
      ) async {
        await pump(tester, locale, scale: scale);

        expect(
          tester.takeException(),
          isNull,
          reason: 'the chip is the only thing on the row, so it must fit it',
        );
        expect(
          find.bySemanticsIdentifier('home-fasting-chip'),
          findsOneWidget,
        );
      });
    }
  }
}

FastingBloc _blocWithActiveSession() {
  final repo = _FakeFastingRepository()
    ..sessions.add(
      FastingSessionEntity(
        id: 'fast-1',
        // Ten hours in, on a sixteen-hour target: the mid-fast state the
        // overflow was found in, not the trivially short one at the start.
        startedAt: DateTime.now().subtract(const Duration(hours: 10)),
        targetDurationMinutes: 16 * 60,
      ),
    );
  final config = _FakeConfigRepository();
  return FastingBloc(
    GetConfigUsecase(config),
    GetActiveFastingSessionUseCase(repo),
    StartFastingUseCase(repo),
    CancelFastingUseCase(repo),
    CompleteFastingUseCase(repo),
    AcknowledgeFastingWarningUseCase(config),
  );
}

/// A repository whose active session is whatever the test put in the list.
///
/// It extends the real one rather than implementing it: `FastingRepository`
/// is a concrete class holding a data source, so `implements` leaves every
/// method to `noSuchMethod` and `getActiveSession` never answers.
class _FakeFastingRepository extends FastingRepository {
  final List<FastingSessionEntity> sessions = [];

  _FakeFastingRepository() : super(FastingDataSource(HiveDBProvider()));

  @override
  Future<FastingSessionEntity?> getActiveSession() async =>
      sessions.where((s) => s.isActive).firstOrNull;
}

class _FakeConfigRepository implements ConfigRepository {
  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    // The chip only appears past the content warning: without this the bloc
    // answers `FastingWarningRequired` and the home surface shows nothing.
    fastingWarningAcknowledged: true,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}
