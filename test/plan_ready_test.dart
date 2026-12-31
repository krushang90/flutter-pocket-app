import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/onboarding/presentation/plan_ready_screen.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_flow_screens.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_ready_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _day(int n, {bool rest = false, List<String>? muscles}) => {
      'day_index': n,
      'is_rest': rest,
      'session_kind': rest ? 'rest' : 'core_equip',
      'workout_plan_day_muscles': [
        for (final code in muscles ?? const ['glutes', 'legs'])
          if (!rest) {'muscle_code': code},
      ],
      'exercises': [
        if (!rest) {'exercise_name': 'Squat'},
      ],
    };

List<Map<String, dynamic>> _week(Set<int> workouts, {List<String>? muscles}) => [
      for (var n = 1; n <= 7; n++)
        _day(n, rest: !workouts.contains(n), muscles: muscles),
    ];

MemberDashboard _dash({
  Set<int> workouts = const {1, 2, 3, 4, 5},
  List<String>? muscles,
  Map<String, dynamic> plan = const {},
  String place = 'home',
}) =>
    MemberDashboard(
      stats: const {},
      runtime: const {},
      exercises: const [],
      profile: {
        'training_place': place,
        'goal': 'stay_fit',
        'experience_level': 'Advanced',
      },
      planDays: _week(workouts, muscles: muscles),
      todayDayIndex: 0,
      streak: 0,
      weekBars: const [],
      hasActivePlan: true,
      activePlan: {
        'id': 'p2',
        'goal': 'muscle_building',
        'level': 'Beginner',
        'area': 'full_body',
        'plan_kind': 'guided',
        'duration_min': 60,
        ...plan,
      },
    );

class _FakeAuth extends AuthController {
  _FakeAuth(this.answers);

  /// One entry per generate call: null is success, text is the error.
  final List<String?> answers;
  var generated = 0;
  var finished = 0;
  Completer<void>? gate;

  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.needsPlanGeneration, phone: '1');

  @override
  Future<bool> completePlanGeneration() async {
    await gate?.future;
    final error = answers[generated++];
    state = state.copyWith(error: error, clearError: error == null);
    return error == null;
  }

  @override
  Future<void> finishFirstPlanReminder() async => finished++;
}

class _FakeDashboard extends MemberDashboardController {
  _FakeDashboard(this.data, {this.failures = 0});

  final MemberDashboard data;
  int failures;

  @override
  Future<MemberDashboard> build() async => data;

  @override
  Future<void> refresh() async {
    state = failures-- > 0
        ? AsyncError(
            ApiFailure('Could not load plan', endpoint: '/plans/active'),
            StackTrace.empty,
          )
        : AsyncData(data);
  }
}

class _FakePrefs extends Final9PrefsController {
  final patches = <Final9Prefs>[];

  @override
  Final9PrefsUi build() => const Final9PrefsUi(prefs: Final9Prefs(), ready: true);

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async =>
      patches.add(next);
}

class _FakeRepo implements PocketMemberRepository {
  var failProfile = false;
  var generated = 0;

  @override
  Future<Map<String, dynamic>> fetchRuntime() async => {};

  @override
  Future<Map<String, dynamic>> fetchProfile() async {
    if (failProfile) {
      throw ApiFailure('Profile is down', endpoint: '/members/me');
    }
    return {
      'member': {'training_place': 'home', 'experience_level': 'beginner'},
    };
  }

  @override
  Future<Map<String, dynamic>> fetchEquipment({String? place}) async =>
      {'equipment': []};

  @override
  Future<void> syncPlanPrefsToNest({required Final9Prefs prefs}) async {}

  @override
  Future<Map<String, dynamic>> buildGeneratePayloadFromServer({
    Final9Prefs? prefs,
    Map<String, dynamic>? profile,
    Map<String, dynamic>? runtime,
    Map<String, dynamic>? customPlan,
  }) async =>
      {};

  @override
  Future<Map<String, dynamic>> generateAndVerifyPlan([
    Map<String, dynamic>? body,
  ]) async {
    generated++;
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Env {
  final auth = _FakeAuth([null]);
  final prefs = _FakePrefs();
  final repo = _FakeRepo();
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  _FakeAuth? auth,
  _FakeDashboard? dashboard,
  _FakePrefs? prefs,
  _FakeRepo? repo,
  Size size = const Size(400, 1400),
  double scale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final env = _Env();
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      authControllerProvider.overrideWith(() => auth ?? env.auth),
      memberDashboardProvider
          .overrideWith(() => dashboard ?? _FakeDashboard(_dash())),
      final9PrefsProvider.overrideWith(() => prefs ?? env.prefs),
      pocketMemberRepositoryProvider.overrideWithValue(repo ?? env.repo),
    ],
  );
  addTearDown(container.dispose);
  container.listen(memberDashboardProvider, (_, _) {});
  await tester.runAsync(() => container.read(memberDashboardProvider.future));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(
        path: '/app/home',
        builder: (_, _) => const Scaffold(body: Text('HOME PAGE')),
      ),
      GoRoute(
        path: '/app/plan-setup',
        builder: (_, _) => const Scaffold(body: Text('SETUP PAGE')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Outfit'),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Widget _view(MemberDashboard data, {int weekday = 1, String? note}) =>
    PlanReadyView(
      status: PlanReadyStatus.ready,
      dashboard: data,
      fallbackMinutes: 45,
      title: 'Your plan is ready!',
      primaryLabel: 'Start my plan',
      onPrimary: () {},
      onEdit: () {},
      onRetry: () {},
      note: note,
      signupStep: true,
      weekday: weekday,
    );

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    Future<void> load(String family, File file) async {
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      await (FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }

    await load('Outfit', File('assets/fonts/Outfit-Variable.ttf'));
    final flutter = Platform.environment['FLUTTER_ROOT'];
    await load(
      'MaterialIcons',
      File(
        '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
    );
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('schedule', () {
    List<String> labels(List<PlanReadyRow> rows) => [
          for (final row in rows)
            row.rest ? 'R ${row.title}' : 'D${row.dayNumbers.single}',
        ];

    test('5 days: weekend is one rest row', () {
      final rows = planReadyRows(_week({1, 2, 3, 4, 5}));
      expect(labels(rows), ['D1', 'D2', 'D3', 'D4', 'D5', 'R Saturday & Sunday']);
      expect(planReadyRange(rows), 'Mon – Fri');
    });

    test('midweek rest keeps the backend day numbers', () {
      final rows = planReadyRows(_week({1, 2, 4, 5}));
      expect(
        labels(rows),
        ['D1', 'D2', 'R Wednesday', 'D4', 'D5', 'R Saturday & Sunday'],
      );
      expect(planReadyRange(rows), '4 days');
    });

    test('7 days has no rest row; three rest days are a range', () {
      final all = planReadyRows(_week({1, 2, 3, 4, 5, 6, 7}));
      expect(all.any((r) => r.rest), isFalse);
      expect(planReadyRange(all), 'Mon – Sun');
      expect(
        labels(planReadyRows(_week({1, 2, 3, 4}))).last,
        'R Friday – Sunday',
      );
    });

    test('a weekday missing from the plan is a rest day', () {
      expect(
        labels(planReadyRows([_day(1), _day(3), _day(5)])),
        ['D1', 'R Tuesday', 'D3', 'R Thursday', 'D5', 'R Saturday & Sunday'],
      );
      expect(planReadyRows(const []), isEmpty);
    });

    test('FIRST is today, the next workout, or Monday after the week', () {
      final rows = planReadyRows(_week({1, 2, 4, 5}));
      expect(planReadyFirstDay(rows, 2), 2);
      expect(planReadyFirstDay(rows, 3), 4);
      expect(planReadyFirstDay(rows, 6), 1);
      expect(planReadyFirstDay(const [], 1), isNull);
    });
  });

  test('summary reads the saved plan, not the profile', () {
    final s = PlanReadySummary.of(_dash(), 45);
    expect([s.goal, s.level, s.split, s.minutes],
        ['Muscle Building', 'Beginner', 'Full Body', 60]);
    expect(s.tailored, contains('home equipment'));
    expect(
      PlanReadySummary.of(_dash(place: 'gym'), 45).tailored,
      contains('gym equipment'),
    );
    for (final none in [
      _dash(place: 'none'),
      _dash(plan: {'plan_kind': 'section4'}),
    ]) {
      expect(
        PlanReadySummary.of(none, 45).tailored,
        contains('No equipment needed'),
      );
    }
    expect(
      PlanReadySummary.of(_dash(plan: {'plan_kind': 'custom'}), 45).split,
      'Custom',
    );
  });

  testWidgets('shows the live plan and its message', (tester) async {
    await _pump(
      tester,
      _view(_dash(plan: {'message': 'Lighter first week.'}), weekday: 4),
    );
    expect(find.text('YOUR 5-DAY SCHEDULE'), findsOneWidget);
    expect(find.text('5 days · 60 min'), findsOneWidget);
    expect(find.text('60 min'), findsNWidgets(5));
    expect(find.text('Core + Equip. (Glutes + Legs)'), findsNWidgets(5));
    expect(find.text('FIRST'), findsOneWidget);
    expect(find.text('Lighter first week.'), findsOneWidget);
  });

  testWidgets('signup: building, then ready', (tester) async {
    final auth = _FakeAuth([null])..gate = Completer<void>();
    await _pump(tester, const PlanReadyScreen(), auth: auth, settle: false);
    await tester.pump();
    expect(find.text('Building your plan…'), findsOneWidget);
    expect(find.text('Your plan is ready!'), findsNothing);
    expect(find.text('Start my plan'), findsNothing);
    auth.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Your plan is ready!'), findsOneWidget);
    expect(find.text('Want a workout reminder?'), findsNothing);
  });

  testWidgets('signup: a failed build can be tried again', (tester) async {
    final auth = _FakeAuth(['No exercises found', null]);
    await _pump(tester, const PlanReadyScreen(), auth: auth);
    expect(find.text('No exercises found'), findsOneWidget);
    expect(find.text('Your plan is ready!'), findsNothing);
    await _tap(tester, 'Try again');
    expect(find.text('Your plan is ready!'), findsOneWidget);
    expect(auth.generated, 2);
  });

  testWidgets('signup: a failed load does not generate twice', (tester) async {
    final auth = _FakeAuth([null]);
    await _pump(
      tester,
      const PlanReadyScreen(),
      auth: auth,
      dashboard: _FakeDashboard(_dash(), failures: 1),
    );
    expect(find.text('Your plan is ready!'), findsNothing);
    await _tap(tester, 'Try again');
    expect(find.text('Your plan is ready!'), findsOneWidget);
    expect(auth.generated, 1);
  });

  testWidgets('signup: closing the reminder sheet stays here', (tester) async {
    final auth = _FakeAuth([null]);
    final prefs = _FakePrefs();
    await _pump(tester, const PlanReadyScreen(), auth: auth, prefs: prefs);
    await _tap(tester, 'Start my plan');
    expect(find.text('Want a workout reminder?'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.text('Your plan is ready!'), findsOneWidget);
    expect(prefs.patches, isEmpty);
    expect(auth.finished, 0);

    await _tap(tester, 'Start my plan');
    await _tap(tester, 'Yes, set time');
    expect(find.text('HOME PAGE'), findsOneWidget);
    expect(prefs.patches.single.reminderEnabled, isTrue);
    expect(auth.finished, 1);
  });

  testWidgets('signup: Edit preferences and back open Plan Setup', (tester) async {
    final prefs = _FakePrefs();
    await _pump(tester, const PlanReadyScreen(), prefs: prefs);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Want a workout reminder?'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    await _tap(tester, 'Edit preferences');
    await _tap(tester, 'Not now');
    expect(find.text('SETUP PAGE'), findsOneWidget);
    expect(prefs.patches.single.reminderEnabled, isFalse);
  });

  testWidgets('new plan: failed, try again, then Home', (tester) async {
    final repo = _FakeRepo()..failProfile = true;
    await _pump(tester, const NewPlanReadyScreen(), repo: repo);
    expect(find.text('Your new plan is ready!'), findsNothing);
    expect(find.text('Back to Plan Setup'), findsOneWidget);
    expect(repo.generated, 0);

    repo.failProfile = false;
    await _tap(tester, 'Try again');
    expect(find.text('Your new plan is ready!'), findsOneWidget);
    expect(find.textContaining('At least 60%'), findsOneWidget);
    expect(find.textContaining('Step 15'), findsNothing);
    expect(repo.generated, 1);
    await _tap(tester, 'Go to Home');
    expect(find.text('HOME PAGE'), findsOneWidget);
  });

  testWidgets('new plan: Edit preferences opens Plan Setup', (tester) async {
    await _pump(tester, const NewPlanReadyScreen());
    await _tap(tester, 'Edit preferences');
    expect(find.text('SETUP PAGE'), findsOneWidget);
  });

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('fits at $width px, text $scale', (tester) async {
        await _pump(
          tester,
          _view(
            _dash(
              workouts: {1, 2, 4, 5},
              muscles: ['shoulders', 'traps_neck', 'lower_back', 'hamstrings'],
              plan: {'plan_kind': 'custom', 'duration_min': 120},
            ),
            note: 'Built from your latest Plan Setup.',
          ),
          size: Size(width, 2400),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('FIRST'), findsOneWidget);
        expect(find.text('Edit preferences'), findsOneWidget);
      });
    }
  }

  // Render for comparing with the mockup; run with --update-goldens.
  testWidgets('render', (tester) async {
    await _pump(tester, _view(_dash()), size: const Size(390, 900));
    await expectLater(
      find.byType(PlanReadyView),
      matchesGoldenFile('../build/plan_ready.png'),
    );
  }, skip: !autoUpdateGoldenFiles);
}
