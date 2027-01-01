import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/core/storage/token_store.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/workout/domain/active_session.dart';
import 'package:pocket_app/features/workout/presentation/workout_flow_screens.dart';
import 'package:pocket_app/features/workout/presentation/workout_nav.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A row as Nest `GET /sessions/today` sends it.
Map<String, dynamic> _row(
  String key,
  String name, {
  String block = 'core',
  bool hold = false,
}) => {
  'id': 'sex-$key',
  'exercise_id': 'cat-$key',
  'outcome': 'pending',
  'plan_block': block,
  'catalog': {'id': 'cat-$key', 'name': name, 'is_hold': hold},
  'plan_sets': block == 'cardio' ? 1 : 3,
  'plan_reps_max': hold || block == 'cardio' ? 1 : 20,
  'plan_hold_seconds': hold ? 45 : null,
  'hold_set_seconds': hold ? [45, 45, 60] : null,
  'plan_sec_per_rep': hold ? 45 : 3,
  'default_weight_kg': null,
  'rest_set_sec': 60,
  'rest_after_sec': block == 'cardio' ? 0 : 120,
  'set_logs': const [],
};

Map<String, dynamic> _option(String key, String name, {bool pick = false}) => {
  'id': 'cat-$key',
  'name': name,
  'exercise_type': 'core',
  'image_url': null,
  'figure_url': null,
  'algorithm_pick': pick,
};

class _Tokens implements TokenStore {
  @override
  Future<String?> readToken() async => 'live-token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Acts like Nest: a swap changes what the next GET today returns.
class _FakeRepo implements PocketMemberRepository {
  _FakeRepo(this.rows, {this.replacements = const {}});

  final List<Map<String, dynamic>> rows;
  final Map<String, Map<String, dynamic>> replacements;
  final calls = <String>[];
  Map<String, dynamic> options = {'ok': true, 'items': const []};
  ApiFailure? optionsError;
  ApiFailure? swapError;
  var offerSwap = false;
  var failToday = false;

  @override
  final ApiClient api = ApiClient(tokenStore: _Tokens());

  @override
  Future<Map<String, dynamic>> fetchTodaySession() async {
    calls.add('today');
    if (failToday) throw ApiFailure('Could not reach Pocket.');
    return {
      'session': {'id': 'session-1', 'status': 'in_progress'},
      'exercises': [for (final row in rows) Map<String, dynamic>.from(row)],
    };
  }

  @override
  Future<Map<String, dynamic>> fetchSwapOptions(
    String sessionId,
    String sessionExerciseId,
  ) async {
    calls.add('options $sessionId $sessionExerciseId');
    if (optionsError case final error?) throw error;
    return options;
  }

  @override
  Future<Map<String, dynamic>> swapNestExercise(
    String sessionId,
    String sessionExerciseId, {
    required String reason,
    String? exerciseId,
  }) async {
    calls.add('swap $sessionId $sessionExerciseId $reason $exerciseId');
    if (swapError case final error?) throw error;
    final index = rows.indexWhere((r) => r['id'] == sessionExerciseId);
    final next = replacements[exerciseId]!;
    rows[index] = {
      ...next,
      'id': sessionExerciseId,
      'outcome': rows[index]['outcome'],
    };
    return {
      'ok': true,
      'sets': 4,
      'reps_min': 10,
      'reps_max': 12,
      // Nest falls back to the old exercise's seconds when the new has none.
      'hold_seconds': 45,
      'rest_set_sec': 40,
      'rest_after_sec': 100,
    };
  }

  @override
  Future<Map<String, dynamic>> skipNestExercise(
    String sessionId,
    String sessionExerciseId, {
    bool confirmHalf = false,
  }) async {
    calls.add('skip $sessionExerciseId');
    rows.firstWhere((r) => r['id'] == sessionExerciseId)['outcome'] = 'skipped';
    return {'ok': true, 'offer_swap': offerSwap};
  }

  @override
  Future<Map<String, dynamic>> redoNestExercise(
    String sessionId,
    String sessionExerciseId,
  ) async {
    calls.add('redo $sessionExerciseId');
    rows.firstWhere((r) => r['id'] == sessionExerciseId)['outcome'] = 'pending';
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> logNestSets(
    String sessionId,
    String sessionExerciseId, {
    required List<Map<String, dynamic>> sets,
    String? outcome,
  }) async => {'ok': true};

  @override
  Future<Map<String, dynamic>> postWorkoutProgress(
    Map<String, dynamic> data,
  ) async => {'ok': true};

  List<String> get posts =>
      calls.where((c) => c != 'today' && !c.startsWith('options')).toList();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDashboard extends MemberDashboardController {
  @override
  Future<MemberDashboard> build() async => const MemberDashboard(
    stats: {},
    runtime: {},
    exercises: [],
    profile: {'id': 'm1', 'experience': 'beginner'},
    planDays: [],
    todayDayIndex: 0,
    streak: 0,
    weekBars: [],
    hasActivePlan: true,
  );
}

class _FakePrefs extends Final9PrefsController {
  @override
  Final9PrefsUi build() => const Final9PrefsUi(
    prefs: Final9Prefs(cardioEnabled: true, proWorkoutEnabled: true),
    ready: true,
  );

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async =>
      state = Final9PrefsUi(prefs: next, dirty: markDirty, ready: true);
}

class _FakeUi extends PocketUiController {
  @override
  PocketUiState build() => const PocketUiState(
    skipCounts: {'sex-crunch': 5, 'cat-crunch': 5},
  );
}

class _Pages extends NavigatorObserver {
  final opened = <String>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _add(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _add(newRoute);

  void _add(Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name != null && name.startsWith('/')) opened.add(name);
  }
}

class _App {
  _App(this.tester, this.container, this.router, this.pages);

  final WidgetTester tester;
  final ProviderContainer container;
  final GoRouter router;
  final _Pages pages;

  String get path => router.state.uri.path;
  WorkoutSessionController get session =>
      container.read(workoutSessionProvider.notifier);
  ActiveSession get active => container.read(workoutSessionProvider).session!;
  List<String> get hidden =>
      container.read(final9PrefsProvider).prefs.dontShowAgainIds;

  /// Fixed pumps: a busy button spins and a notice closes by itself.
  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(String text) async {
    final finder = find.text(text).last;
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder, warnIfMissed: false);
    await settle();
  }

  /// Opens the slider and taps Swap or Skip in it.
  Future<void> customise(String label) async {
    await tap('Customise exercise');
    await tap(label);
  }

  /// Unmounts the screens, then lets notices and saves finish.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }
}

const _screens = <String, Widget>{
  '/app/workout-log': WorkoutLogScreen(),
  '/app/workout-hold': WorkoutHoldScreen(),
  '/app/workout-cardio': WorkoutCardioScreen(),
  '/app/workout-pro': WorkoutProScreen(),
};

Future<_App> _open(WidgetTester tester, _FakeRepo repo) async {
  tester.view.physicalSize = const Size(420, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = _container(repo);
  final pages = _Pages();
  final router = GoRouter(
    initialLocation: '/app/workout',
    observers: [pages],
    routes: [
      for (final path in const [
        '/app/workout',
        '/app/workout-summary',
        '/app/workout-rest',
        '/app/health-safety',
      ])
        GoRoute(path: path, builder: (_, _) => Scaffold(body: Text(path))),
      for (final MapEntry(:key, :value) in _screens.entries)
        GoRoute(path: key, builder: (_, _) => value),
    ],
  );
  addTearDown(router.dispose);
  final app = _App(tester, container, router, pages);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await app.session.bootstrap();
  router.push(workoutRouteForExercise(app.active.currentExercise));
  await app.settle();
  return app;
}

ProviderContainer _container(_FakeRepo repo) {
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      pocketMemberRepositoryProvider.overrideWithValue(repo),
      memberDashboardProvider.overrideWith(_FakeDashboard.new),
      final9PrefsProvider.overrideWith(_FakePrefs.new),
      pocketUiProvider.overrideWith(_FakeUi.new),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

const _busy = 'Machine busy / not available today';
const _dontLike = "I don't like it";
const _closed = 'Swap and Skip close once a set is done';

final _plank = _row('plank', 'Forearm Plank', hold: true);
final _crunch = _row('crunch', 'Crunch');
final _legRaise = _row('leg', 'Leg Raise');
final _bike = _row('bike', 'Stationary Bicycle', block: 'cardio');
final _treadmill = _row('tread', 'Treadmill Walk', block: 'cardio');

_FakeRepo _coreRepo({bool holdFirst = false}) {
  final first = holdFirst ? _plank : _crunch;
  final other = holdFirst ? _legRaise : _plank;
  return _FakeRepo(
    [Map.of(first), _row('twist', 'Russian Twist')],
    replacements: {'${other['exercise_id']}': other},
  )..options = {
    'ok': true,
    'algorithm_pick_id': other['exercise_id'],
    'relaxed_plan_filter': true,
    'message': null,
    'items': [
      _option(
        '${other['exercise_id']}'.substring(4),
        '${(other['catalog'] as Map)['name']}',
        pick: true,
      ),
      _option('dead', 'Dead Bug'),
    ],
  };
}

void main() {
  group('exercise type', () {
    test('Nest is_hold and plan_block win over the name', () {
      expect(workoutIsHold(_plank), isTrue);
      expect(workoutIsHold(_row('up', 'Plank Up Down')), isFalse);
      expect(workoutIsHold(_row('bug', 'Dead Bug', hold: true)), isTrue);
      expect(workoutIsHold({'name': 'Side Plank'}), isTrue);
      expect(
        workoutIsHold({'name': 'Side Plank', 'plan_hold_seconds': null}),
        isFalse,
      );
      final row = _row('r', 'Seated Rowing Machine', block: 'equipment');
      expect(workoutRouteForExercise(row), '/app/workout-log');
      expect(workoutRouteForExercise(_bike), '/app/workout-cardio');
    });

    test('only Equipment, Core and Cardio can swap', () {
      expect(workoutCanSwap(_crunch), isTrue);
      expect(workoutCanSwap(_bike), isTrue);
      for (final name in ['Skater', 'Mountain Climber', 'Jumping Jack']) {
        expect(workoutCanSwap({'name': name, 'plan_block': 'core'}), isFalse);
      }
      expect(workoutCanSwap(_row('f', 'High Knees', block: 'floor')), isFalse);
      expect(workoutCanSwap(_row('p', 'Quad Hold', block: 'pro')), isFalse);
    });

    test('hold seconds use the Nest list and never a rep length', () {
      List<int> holds(Map<String, dynamic> ex, int sets) => workoutHoldSeconds(
        ex,
        setCount: sets,
        experience: 'beginner',
      );
      expect(holds(_plank, 3), [45, 45, 60]);
      expect(holds(_plank, 4), [45, 45, 60, 60]);
      expect(holds({'plan_sec_per_rep': 3}, 2), [45, 45]);
    });
  });

  group('session controller', () {
    test('path has the session row id and the body the catalog id', () async {
      final repo = _coreRepo();
      final container = _container(repo);
      final session = container.read(workoutSessionProvider.notifier);
      await session.bootstrap();
      await session.swapOptionsFor('sex-crunch');
      final result = await session.swapExercise(
        'sex-crunch',
        reason: 'busy',
        replacementId: 'cat-plank',
      );
      expect(result.ok, isTrue);
      expect(repo.calls, contains('options session-1 sex-crunch'));
      expect(repo.posts, ['swap session-1 sex-crunch busy cat-plank']);
    });

    test('an unknown row gives the message and calls no swap API', () async {
      final repo = _coreRepo();
      final session = _container(repo).read(workoutSessionProvider.notifier);
      await session.bootstrap();
      await expectLater(
        session.swapOptionsFor('sex-gone'),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            "Could not find this exercise in today's session. Try again.",
          ),
        ),
      );
      final result = await session.swapExercise(
        'sex-gone',
        reason: 'busy',
        replacementId: 'cat-plank',
      );
      expect(result.swapped, isFalse);
      expect(repo.calls.where((c) => c != 'today'), isEmpty);
    });

    test('new form is applied, old one is gone, other rows stay', () async {
      final repo = _coreRepo(holdFirst: true);
      final container = _container(repo);
      final session = container.read(workoutSessionProvider.notifier);
      await session.bootstrap();
      ActiveSession active() => container.read(workoutSessionProvider).session!;
      active().byExerciseId['sex-twist']!.sets.first.reps = '17';
      await session.swapExercise(
        'sex-plank',
        reason: 'busy',
        replacementId: 'cat-leg',
      );
      final row = active().exercisesById['sex-plank']!;
      expect(active().currentId, 'sex-plank');
      expect(row['exercise_id'], 'cat-leg');
      expect(row['rest_set_sec'], 40);
      expect(row['rest_after_sec'], 100);
      expect(row['plan_hold_seconds'], isNull);
      expect(active().byExerciseId['sex-plank']!.sets, hasLength(4));
      expect(active().byExerciseId['sex-plank']!.targetReps, '12');
      expect(active().byExerciseId['sex-twist']!.sets.first.reps, '17');
    });

    test('a failed reload is retried without a second swap', () async {
      final repo = _coreRepo();
      final session = _container(repo).read(workoutSessionProvider.notifier);
      await session.bootstrap();
      repo.failToday = true;
      final result = await session.swapExercise(
        'sex-crunch',
        reason: 'busy',
        replacementId: 'cat-plank',
      );
      expect(result.swapped, isTrue);
      expect(result.error, swapReloadFailedMessage);
      expect(session.hasUnloadedSwap('sex-crunch'), isTrue);
      repo.failToday = false;
      expect((await session.loadSwappedExercise()).ok, isTrue);
      expect(session.hasUnloadedSwap('sex-crunch'), isFalse);
      expect(repo.posts, hasLength(1));
    });
  });

  group('swap', () {
    testWidgets('reps to hold: relaxed list, hold screen, new timer', (
      tester,
    ) async {
      final repo = _coreRepo();
      final app = await _open(tester, repo);
      expect(app.path, '/app/workout-log');
      await app.customise('Swap');
      expect(find.textContaining('Equipment and Core'), findsOneWidget);
      await app.tap(_busy);
      expect(find.text('Plan pick'), findsOneWidget);
      expect(find.text('Dead Bug'), findsOneWidget);
      app.pages.opened.clear();
      await app.tap('Forearm Plank');
      expect(app.path, '/app/workout-hold');
      expect(app.pages.opened, ['/app/workout-hold']);
      expect(find.text('0:45'), findsWidgets);
      expect(app.hidden, isEmpty);
      await app.close();
    });

    testWidgets('hold to reps: log screen without the old timer', (
      tester,
    ) async {
      final app = await _open(tester, _coreRepo(holdFirst: true));
      expect(app.path, '/app/workout-hold');
      await app.customise('Swap');
      await app.tap(_busy);
      app.pages.opened.clear();
      await app.tap('Leg Raise');
      expect(app.path, '/app/workout-log');
      expect(app.pages.opened, ['/app/workout-log']);
      expect(find.byType(WorkoutHoldScreen), findsNothing);
      expect(find.text('Leg Raise'), findsOneWidget);
      await app.close();
    });

    testWidgets("I don't like it saves the catalog id after success only", (
      tester,
    ) async {
      final repo = _coreRepo()
        ..swapError = ApiFailure('Swap limit reached for today (1)');
      final app = await _open(tester, repo);
      await app.customise('Swap');
      await app.tap(_dontLike);
      await app.tap('Forearm Plank');
      expect(find.text('Swap limit reached for today (1)'), findsOneWidget);
      expect(app.path, '/app/workout-log');
      expect(app.hidden, isEmpty);
      repo.swapError = null;
      await app.customise('Swap');
      await app.tap(_dontLike);
      await app.tap('Forearm Plank');
      expect(app.hidden, ['cat-crunch']);
      expect(app.container.read(final9PrefsProvider).dirty, isFalse);
      await app.close();
    });

    testWidgets('pain opens Health & Safety over the new exercise', (
      tester,
    ) async {
      final app = await _open(tester, _coreRepo());
      await app.customise('Swap');
      await app.tap('Pain');
      await app.tap('Forearm Plank');
      expect(app.path, '/app/health-safety');
      app.router.pop();
      await app.settle();
      expect(app.path, '/app/workout-hold');
      await app.close();
    });

    testWidgets('empty list and refusals show the Nest message', (
      tester,
    ) async {
      final repo = _coreRepo()
        ..options = {'ok': true, 'items': const [], 'message': 'From Nest'};
      final app = await _open(tester, repo);
      await app.customise('Swap');
      await app.tap(_busy);
      expect(find.text('From Nest'), findsOneWidget);
      for (final message in const [
        'Pro Workout stretches cannot be swapped',
        'Floor Work cannot be swapped',
        _closed,
        'Can only swap a pending exercise',
      ]) {
        repo.optionsError = ApiFailure(message, statusCode: 400);
        await app.customise('Swap');
        await app.tap(_busy);
        expect(find.text(message), findsOneWidget);
      }
      expect(repo.posts, isEmpty);
      await app.close();
    });

    testWidgets('cardio uses Nest and shows the treadmill refusal', (
      tester,
    ) async {
      final repo =
          _FakeRepo(
              [Map.of(_bike)],
              replacements: {'cat-tread': _treadmill},
            )
            ..options = {
              'items': [_option('tread', 'Treadmill Walk', pick: true)],
            }
            ..swapError = ApiFailure(
              'Treadmill cannot sit on consecutive plan days',
            );
      final app = await _open(tester, repo);
      expect(app.path, '/app/workout-cardio');
      expect(find.textContaining('Change it before you log'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await app.customise('Swap');
      expect(find.textContaining('50%'), findsNothing);
      await app.tap(_busy);
      await app.tap('Treadmill Walk');
      expect(
        find.text('Treadmill cannot sit on consecutive plan days'),
        findsOneWidget,
      );
      expect(find.text('Stationary Bicycle'), findsOneWidget);
      repo.swapError = null;
      await app.customise('Swap');
      await app.tap(_busy);
      await app.tap('Treadmill Walk');
      expect(app.path, '/app/workout-cardio');
      expect(find.text('Treadmill Walk'), findsOneWidget);
      expect(find.text('Stationary Bicycle'), findsNothing);
      expect(find.text('15:00'), findsOneWidget);
      expect(app.active.byExerciseId['sex-bike']!.sets, hasLength(1));
      await app.close();
    });
  });

  group('closed after the first set', () {
    for (final (name, row, canSwap) in [
      ('log', _crunch, true),
      ('hold', _plank, true),
      ('cardio', _bike, true),
      ('pro', _row('quad', 'Quad Stretch', block: 'pro'), false),
      ('floor', _row('skater', 'Skater', block: 'floor'), false),
    ]) {
      testWidgets(name, (tester) async {
        final repo = _FakeRepo([
          Map.of(row),
          _row('twist', 'Russian Twist'),
        ]);
        final app = await _open(tester, repo);
        await app.tap('Customise exercise');
        expect(find.text('Swap'), canSwap ? findsOneWidget : findsNothing);
        expect(find.text('Skip'), findsOneWidget);
        await app.tap('Discard');
        app.active.byExerciseId['${row['id']}']!.sets.first.status =
            SetStatus.done;
        tester
            .element(find.byType(_screens[app.path]!.runtimeType))
            .markNeedsBuild();
        await app.settle();
        final before = repo.calls.length;
        // Equipment and Core keep the set stepper; the others have nothing left.
        final sets = name == 'log' || name == 'hold';
        expect(
          find.text('Customise exercise'),
          sets ? findsOneWidget : findsNothing,
        );
        if (sets) {
          await app.tap('Customise exercise');
          expect(find.byTooltip('More sets'), findsOneWidget);
          expect(find.text('Swap'), findsNothing);
          expect(find.text('Skip'), findsNothing);
          await app.tap('Discard');
        }
        expect(repo.calls.length, before);
        await app.close();
      });
    }

    testWidgets('logging set 1 on the log screen closes both', (tester) async {
      final app = await _open(tester, _coreRepo());
      await tester.tap(find.byIcon(Icons.check).first);
      await app.settle();
      await app.tap('Skip rest');
      expect(app.session.swapSkipClosed('sex-crunch'), isTrue);
      await app.tap('Customise exercise');
      expect(find.text('Swap'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      await app.close();
    });
  });

  group('3-skip offer', () {
    Future<void> skip(_App app) async {
      await app.customise('Skip');
      await app.tap('Skip');
      if (find.text('Skip it').evaluate().isNotEmpty) await app.tap('Skip it');
    }

    testWidgets('local skip counts never open it', (tester) async {
      final app = await _open(tester, _coreRepo());
      await skip(app);
      expect(find.text('Swap this exercise?'), findsNothing);
      expect(app.active.currentId, 'sex-twist');
      await app.close();
    });

    testWidgets('offer_swap swaps, redoes and opens the new exercise', (
      tester,
    ) async {
      final repo = _coreRepo()..offerSwap = true;
      final app = await _open(tester, repo);
      await skip(app);
      expect(find.text('Swap this exercise?'), findsOneWidget);
      await app.tap("Swap · I don't like it");
      await app.tap('Forearm Plank');
      expect(repo.posts, [
        'skip sex-crunch',
        'swap session-1 sex-crunch dont_like cat-plank',
        'redo sex-crunch',
      ]);
      expect(app.path, '/app/workout-hold');
      expect(app.active.currentId, 'sex-crunch');
      expect(app.active.outcomes['sex-crunch'], ExerciseOutcome.pending);
      expect(app.hidden, ['cat-crunch']);
      await app.close();
    });

    testWidgets('Keep it leaves the row skipped and moves on', (tester) async {
      final repo = _coreRepo()..offerSwap = true;
      final app = await _open(tester, repo);
      await skip(app);
      await app.tap('Keep it');
      expect(repo.posts, ['skip sex-crunch']);
      expect(app.active.outcomes['sex-crunch'], ExerciseOutcome.skipped);
      expect(app.active.currentId, 'sex-twist');
      await app.close();
    });

    testWidgets('it comes before the summary on the last exercise', (
      tester,
    ) async {
      final repo = _coreRepo()..offerSwap = true;
      repo.rows.removeLast();
      final app = await _open(tester, repo);
      await skip(app);
      expect(find.text('Swap this exercise?'), findsOneWidget);
      await app.tap('Keep it');
      expect(app.path, '/app/workout-summary');
      await app.close();
    });

    testWidgets('Floor never gets it', (tester) async {
      final repo = _FakeRepo([
        _row('skater', 'Skater', block: 'floor'),
        _row('twist', 'Russian Twist'),
      ])..offerSwap = true;
      final app = await _open(tester, repo);
      await skip(app);
      expect(find.text('Swap this exercise?'), findsNothing);
      await app.close();
    });
  });

  test("Don't show again loads catalog ids", () async {
    final prefs = await Final9PrefsStore(_PrefsRepo()).load();
    expect(prefs.dontShowAgainIds, ['cat-crunch', 'cat-plank']);
  });
}

class _DontShowApi implements MemberApi {
  @override
  Future<Map<String, dynamic>> fetchDontShow() async => {
    'items': [
      {'id': 'row-1', 'exercise_id': 'cat-crunch', 'name': 'Crunch'},
      'cat-plank',
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PrefsRepo implements PocketMemberRepository {
  @override
  MemberApi get memberApi => _DontShowApi();

  @override
  Future<Map<String, dynamic>> fetchRuntime() async => {'runtime': {}};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
