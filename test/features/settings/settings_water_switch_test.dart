import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/probe_ai_endpoint_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/run_ai_endpoint_probe_usecase.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/settings_screen.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Settings → Display has a water switch, and it has to do something.
///
/// The flag, its Hive field and its ARB key all existed while no screen read
/// any of them: the Home chip and the Trends card were drawn unconditionally.
/// A switch that writes a value nothing reads is worse than a missing one,
/// which is why this drives the tile rather than asserting the key exists.
class _DrivenSettingsBloc extends Fake implements SettingsBloc {
  final _controller = StreamController<SettingsState>.broadcast();
  final List<SettingsEvent> events = [];
  final List<bool> waterWrites = [];

  SettingsState _state = _loaded();

  @override
  SettingsState get state => _state;

  @override
  Stream<SettingsState> get stream => _controller.stream;

  @override
  void add(SettingsEvent event) => events.add(event);

  @override
  void setShowWaterTracking(bool show) => waterWrites.add(show);

  void push(SettingsState state) {
    _state = state;
    _controller.add(state);
  }

  Future<void> dispose() => _controller.close();
}

SettingsLoadedState _loaded({bool showWaterTracking = true}) =>
    SettingsLoadedState(
      '1.0.0',
      false,
      AppThemeEntity.system,
      false,
      showWaterTracking: showWaterTracking,
    );

class _FakeProfileBloc extends Fake implements ProfileBloc {}

class _FakeHomeBloc extends Fake implements HomeBloc {
  final List<HomeEvent> events = [];

  @override
  void add(HomeEvent event) => events.add(event);
}

/// `reloadDiaryAndTrends` dispatches to all three after the write; none of
/// them needs to do anything for this test to prove the switch wrote.
class _FakeDiaryBloc extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) {}
}

class _FakeCalendarDayBloc extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) {}
}

class _FakeTrendsBloc extends Fake implements TrendsBloc {
  @override
  void add(TrendsEvent event) {}
}

class _EmptyStorage implements FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProber extends Fake implements AiEndpointProber {}

Widget _app() => MaterialApp(
  localizationsDelegates: const [
    S.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: S.supportedLocales,
  locale: const Locale('en'),
  home: const SettingsScreen(),
);

/// Scrolls the Display section into view and returns the widget for the water
/// switch's row.
///
/// The list is lazy, so a switch below the fold is not built yet and no finder
/// can see it.
Future<int> _revealWaterTile(WidgetTester tester) async {
  final label = S.of(tester.element(find.byType(SettingsScreen)))
      .settingsShowWaterTrackingLabel;
  await tester.scrollUntilVisible(
    find.text(label),
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  return _waterTileIndex(tester);
}

/// Which of the Display switches is the water one.
///
/// Found by its label rather than by position: inserting a switch above it
/// must not silently point this test at a different setting.
int _waterTileIndex(WidgetTester tester) {
  final label = S.of(tester.element(find.byType(SettingsScreen)))
      .settingsShowWaterTrackingLabel;
  final tiles = find.byType(SwitchListTile).evaluate().toList();
  for (var i = 0; i < tiles.length; i++) {
    final widget = tiles[i].widget as SwitchListTile;
    final title = widget.title;
    if (title is Text && title.data == label) return i;
  }
  fail('no water switch labelled "$label"');
}

void main() {
  late _DrivenSettingsBloc settingsBloc;

  setUp(() {
    settingsBloc = _DrivenSettingsBloc();
    final getIt = GetIt.instance;
    getIt.registerSingleton<SettingsBloc>(settingsBloc);
    getIt.registerSingleton<ProfileBloc>(_FakeProfileBloc());
    getIt.registerSingleton<HomeBloc>(_FakeHomeBloc());
    getIt.registerSingleton<DiaryBloc>(_FakeDiaryBloc());
    getIt.registerSingleton<CalendarDayBloc>(_FakeCalendarDayBloc());
    getIt.registerSingleton<TrendsBloc>(_FakeTrendsBloc());
    final credentials = AiCredentialStorage(_EmptyStorage());
    getIt.registerSingleton<AiCredentialStorage>(credentials);
    getIt.registerSingleton<AiEndpointProbeRunner>(
      AiEndpointProbeRunner(credentials, _FakeProber()),
    );
  });

  tearDown(() async {
    await settingsBloc.dispose();
    await locator.reset();
  });

  testWidgets('the switch exists and starts where the config says', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final row = find.byType(SwitchListTile).at(await _revealWaterTile(tester));
    expect(tester.widget<SwitchListTile>(row).value, isTrue);
  });

  testWidgets('turning it off writes the flag and reloads the screens that '
      'read it', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(
      find.byType(SwitchListTile).at(await _revealWaterTile(tester)),
    );
    await tester.pumpAndSettle();

    expect(settingsBloc.waterWrites, [false]);
    // Home draws the chip from its own bloc, and Trends the card from its
    // own; both keep a stale flag until reloaded.
    expect(
      settingsBloc.events.whereType<LoadSettingsEvent>(),
      isNotEmpty,
      reason: 'the tile must re-read the saved state',
    );
  });

  testWidgets('off reads back as off', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    settingsBloc.push(_loaded(showWaterTracking: false));
    await tester.pumpAndSettle();

    final row = find.byType(SwitchListTile).at(await _revealWaterTile(tester));
    expect(tester.widget<SwitchListTile>(row).value, isFalse);
  });
}
