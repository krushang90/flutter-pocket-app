import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/core/storage/token_store.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/workout/domain/active_session.dart';
import 'package:pocket_app/features/workout/domain/customise_flags.dart';
import 'package:pocket_app/features/workout/presentation/customise_exercise_sheet.dart';
import 'package:pocket_app/features/workout/presentation/workout_flow_screens.dart';
import 'package:pocket_app/features/workout/presentation/workout_nav.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A row as Nest `36e6dd3` sends it. [flags] false acts like an older server.
Map<String, dynamic> _row(
  String key,
  String name, {
  String block = 'equipment',
  bool hold = false,
  int logged = 0,
  bool flags = true,
}) {
  final strength = block == 'equipment' || block == 'core';
  final sets = block == 'cardio' ? 1 : 3;
  return {
    'id': 'sex-$key',
    'exercise_id': 'cat-$key',
    'outcome': logged > 0 ? 'done' : 'pending',
    'logged_sets': logged,
    'plan_block': block,
    'catalog': {'id': 'cat-$key', 'name': name, 'is_hold': hold},
    'plan_sets': sets,
    'plan_reps_max': 12,
    'plan_hold_seconds': hold ? 45 : null,
    'default_weight_kg': null,
    'rest_set_sec': 60,
    'rest_after_sec': 0,
    'set_logs': [
      for (var i = 1; i <= logged; i++) {'set_no': i, 'reps': 12},
    ],
    if (flags) ...{
      'can_adjust_sets': strength,
      'can_swap': (strength || block == 'cardio') && logged == 0,
      'can_skip': logged == 0,
      'skip_needs_confirm': logged == 0,
      'sets_min': 1,
      'planned_sets': logged > 0 ? logged : sets,
    },
  };
}

class _Tokens implements TokenStore {
  @override
  Future<String?> readToken() async => 'live-token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Acts like Nest: the first logged set marks the row done.
class _FakeRepo implements PocketMemberRepository {
  _FakeRepo(this.rows);

  final List<Map<String, dynamic>> rows;
  final skips = <bool>[];
  final logs = <int>[];
  var halfWarning = false;
  var today = 0;

  @override
  final ApiClient api = ApiClient(tokenStore: _Tokens());

  @override
  Future<Map<String, dynamic>> fetchTodaySession() async {
    today++;
    return {
      'session': {'id': 'session-1', 'status': 'in_progress'},
      'exercises': [for (final row in rows) Map<String, dynamic>.from(row)],
    };
  }

  @override
  Future<Map<String, dynamic>> logNestSets(
    String sessionId,
    String sessionExerciseId, {
    required List<Map<String, dynamic>> sets,
    String? outcome,
  }) async {
    logs.add(sets.length);
    final i = rows.indexWhere((r) => r['id'] == sessionExerciseId);
    rows[i] = _row(
      sessionExerciseId.substring(4),
      '${(rows[i]['catalog'] as Map)['name']}',
      block: '${rows[i]['plan_block']}',
      hold: (rows[i]['catalog'] as Map)['is_hold'] == true,
      logged: sets.length,
      flags: rows[i].containsKey('can_skip'),
    );
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> skipNestExercise(
    String sessionId,
    String sessionExerciseId, {
    bool confirmHalf = false,
  }) async {
    skips.add(confirmHalf);
    if (halfWarning && !confirmHalf) {
      throw ApiFailure('Warning', statusCode: 400, code: 'HALF_SKIP_WARNING');
    }
    rows.firstWhere((r) => r['id'] == sessionExerciseId)['outcome'] = 'skipped';
    return {'ok': true};
  }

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
}

const _screens = <String, Widget>{
  '/app/workout-log': WorkoutLogScreen(),
  '/app/workout-hold': WorkoutHoldScreen(),
  '/app/workout-cardio': WorkoutCardioScreen(),
  '/app/workout-pro': WorkoutProScreen(),
};

const _button = 'Customise exercise';
final _stepper = find.byTooltip('More sets');

class _App {
  _App(this.tester, this.container, this.router);

  final WidgetTester tester;
  final ProviderContainer container;
  final GoRouter router;

  WorkoutSessionController get session =>
      container.read(workoutSessionProvider.notifier);
  ActiveSession get active => container.read(workoutSessionProvider).session!;
  int count(String key) => active.byExerciseId['sex-$key']!.sets.length;

  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapOn(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle();
  }

  Future<void> tap(String text) => tapOn(find.text(text).last);

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }
}

ProviderContainer _container(_FakeRepo repo) {
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      pocketMemberRepositoryProvider.overrideWithValue(repo),
      memberDashboardProvider.overrideWith(_FakeDashboard.new),
      final9PrefsProvider.overrideWith(_FakePrefs.new),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<_App> _open(
  WidgetTester tester,
  _FakeRepo repo, {
  Size size = const Size(420, 1500),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = _container(repo);
  final router = GoRouter(
    initialLocation: '/app/workout',
    routes: [
      for (final path in const ['/app/workout', '/app/workout-summary'])
        GoRoute(path: path, builder: (_, _) => Scaffold(body: Text(path))),
      for (final MapEntry(:key, :value) in _screens.entries)
        GoRoute(path: key, builder: (_, _) => value),
    ],
  );
  addTearDown(router.dispose);
  final app = _App(tester, container, router);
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

_FakeRepo _repo(Map<String, dynamic> first) =>
    _FakeRepo([first, _row('row', 'Seated Row'), _row('press', 'Leg Press')]);

void main() {
  group('flags', () {
    test('Nest wins, and a set done on the phone closes Swap and Skip', () {
      final row = _row('a', 'Bench Press')..['can_swap'] = false;
      final open = CustomiseFlags.of(row, logged: false);
      expect((open.canAdjustSets, open.canSwap, open.canSkip),
          (true, false, true));
      final logged = CustomiseFlags.of(_row('a', 'Press'), logged: true);
      expect((logged.canAdjustSets, logged.canSwap, logged.canSkip),
          (true, false, false));
    });

    test('an older server uses the app rules', () {
      CustomiseFlags of(String block) => CustomiseFlags.of(
            _row('a', 'Move', block: block, flags: false),
            logged: false,
          );
      for (final (block, adjust, swap) in [
        ('equipment', true, true),
        ('core', true, true),
        ('cardio', false, true),
        ('floor', false, false),
        ('pro', false, false),
      ]) {
        final flags = of(block);
        expect((flags.canAdjustSets, flags.canSwap), (adjust, swap),
            reason: block);
        expect(flags.canSkip && flags.skipNeedsConfirm, isTrue);
        expect(flags.setsMin, 1);
      }
      expect(CustomiseFlags.of(null, logged: false).any, isFalse);
    });
  });

  group('slider parts', () {
    for (final (name, row, sets, swap) in [
      ('log', _row('a', 'Bench Press'), true, true),
      ('hold', _row('a', 'Plank', block: 'core', hold: true), true, true),
      ('cardio', _row('a', 'Bicycle', block: 'cardio'), false, true),
      ('pro', _row('a', 'Quad Stretch', block: 'pro'), false, false),
      ('floor', _row('a', 'Skater', block: 'floor'), false, false),
    ]) {
      testWidgets(name, (tester) async {
        final app = await _open(tester, _repo(Map.of(row)));
        for (final old in ['− Remove set', '+ Add set', 'Swap', 'Skip']) {
          expect(find.text(old), findsNothing, reason: old);
        }
        await app.tap(_button);
        for (final label in ['Discard', 'Done', 'Skip']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        expect(find.text('Swap'), swap ? findsOneWidget : findsNothing);
        expect(_stepper, sets ? findsOneWidget : findsNothing);
        await app.tap('Discard');
        expect(find.text('Discard'), findsNothing);
        await app.close();
      });
    }

    testWidgets('no action left hides the button', (tester) async {
      final row = _row('a', 'Skater', block: 'floor')..['can_skip'] = false;
      final app = await _open(tester, _repo(row));
      expect(find.text(_button), findsNothing);
      await app.close();
    });

    for (final scale in [1.0, 1.5]) {
      testWidgets('fits a small phone, text $scale', (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final container = _container(
          _repo(_row('a', 'Incline Dumbbell Bench Press With Pause')),
        );
        await container.read(workoutSessionProvider.notifier).bootstrap();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: CustomiseExerciseButton(
                  rowId: 'sex-a',
                  onSwap: () async {},
                  onSkip: () async {},
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text(_button));
        await tester.pumpAndSettle();
        for (final label in ['Discard', 'Done', 'Swap', 'Skip']) {
          await tester.ensureVisible(find.text(label));
          await tester.pump();
          expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, row) in [
      ('cardio', _row('a', 'Bicycle', block: 'cardio')),
      ('pro', _row('a', 'Quad Stretch', block: 'pro')),
    ]) {
      testWidgets('$name scrolls to the button on a small phone', (
        tester,
      ) async {
        final app = await _open(
          tester,
          _repo(Map.of(row)),
          size: const Size(360, 560),
        );
        expect(find.text(_button).hitTestable(), findsNothing);
        await app.tap(_button);
        expect(find.text('Discard'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await app.close();
      });
    }
  });

  group('sets', () {
    testWidgets('Done saves, Discard does not, minimum is 1', (tester) async {
      final app = await _open(tester, _repo(_row('a', 'Bench Press')));
      expect(app.count('a'), 3);
      await app.tap(_button);
      await app.tapOn(_stepper);
      await app.tap('Discard');
      expect(app.count('a'), 3);

      await app.tap(_button);
      await app.tapOn(_stepper);
      await app.tap('Done');
      expect(app.count('a'), 4);
      expect(find.byIcon(Icons.check), findsNWidgets(4));

      await app.tap(_button);
      for (var i = 0; i < 3; i++) {
        await app.tapOn(find.byTooltip('Fewer sets'));
      }
      final minus = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.remove),
          matching: find.byType(IconButton),
        ),
      );
      expect(minus.onPressed, isNull);
      await app.tap('Done');
      expect(app.count('a'), 1);
      await app.close();
    });

    testWidgets('hold rows follow the count', (tester) async {
      final app = await _open(
        tester,
        _repo(_row('a', 'Plank', block: 'core', hold: true)),
      );
      await app.tap(_button);
      await app.tapOn(_stepper);
      await app.tap('Done');
      expect(app.count('a'), 4);
      expect(find.text('Set 4'), findsOneWidget);
      await app.close();
    });

    testWidgets('the limit shows in the open slider', (tester) async {
      final app = await _open(tester, _repo(_row('a', 'Bench Press')));
      // 3 strength rows, so 1 may change.
      app.session.focusExercise(1);
      expect(await app.session.setSetCount(4), isNull);
      app.session.focusExercise(0);
      await app.settle();
      await app.tap(_button);
      await app.tapOn(_stepper);
      await app.tap('Done');
      expect(find.text('Set-adjust limit reached for today (1)'),
          findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
      expect(app.count('a'), 3);
      await app.close();
    });

    test('planned_sets starts the count and a change survives a reload',
        () async {
      final repo = _repo(_row('a', 'Bench Press')..['planned_sets'] = 5);
      final container = _container(repo);
      final session = container.read(workoutSessionProvider.notifier);
      int count() => container
          .read(workoutSessionProvider)
          .session!
          .byExerciseId['sex-a']!
          .sets
          .length;
      await session.bootstrap();
      expect(count(), 5);
      await session.setSetCount(2);
      await session.bootstrap();
      expect(count(), 2);
      // Back to the plan is never an extra change.
      expect(await session.setSetCount(5), isNull);
    });

    test('done sets are never removed', () async {
      final container = _container(_repo(_row('a', 'Bench Press')));
      final session = container.read(workoutSessionProvider.notifier);
      await session.bootstrap();
      await session.completeSet(0);
      await session.completeSet(1);
      expect(session.minSetCount('sex-a'), 2);
      expect(await session.setSetCount(1), 'At least 2 sets.');
    });
  });

  testWidgets('the first logged set closes Swap and Skip and keeps the rest', (
    tester,
  ) async {
    final repo = _repo(_row('a', 'Bench Press'));
    final app = await _open(tester, repo);
    final before = repo.today;
    await app.tapOn(find.byIcon(Icons.check).first);
    await app.tap('Skip rest');
    expect(repo.logs, [1]);
    expect(repo.today, before + 1);
    // Nest now says done with planned_sets 1.
    expect(app.active.exercisesById['sex-a']!['can_skip'], isFalse);
    expect(app.active.outcomes['sex-a'], ExerciseOutcome.pending);
    expect(app.count('a'), 3);
    await app.tap(_button);
    expect(find.text('Swap'), findsNothing);
    expect(find.text('Skip'), findsNothing);
    expect(_stepper, findsOneWidget);
    await app.tap('Discard');
    await app.close();
  });

  group('skip', () {
    for (final (name, row) in [
      ('log', _row('a', 'Bench Press')),
      ('hold', _row('a', 'Plank', block: 'core', hold: true)),
      ('cardio', _row('a', 'Bicycle', block: 'cardio')),
      ('pro', _row('a', 'Quad Stretch', block: 'pro')),
      ('floor', _row('a', 'Skater', block: 'floor')),
    ]) {
      testWidgets('$name asks first, then only Nest asks again', (
        tester,
      ) async {
        final repo = _repo(Map.of(row))..halfWarning = true;
        final app = await _open(tester, repo);
        await app.tap(_button);
        await app.tap('Skip');
        expect(find.text('Skip this exercise?'), findsOneWidget);
        expect(
          find.text(
            'Are you sure you want to skip this exercise? It comes back the next time it is in your plan.',
          ),
          findsOneWidget,
        );
        await app.tap('Do the exercise');
        expect(repo.skips, isEmpty);

        await app.tap(_button);
        await app.tap('Skip');
        await app.tap('Skip');
        expect(repo.skips, [false]);
        expect(find.textContaining('more than half'), findsOneWidget);
        expect(find.textContaining('no pop-up'), findsNothing);
        await app.tap('Skip it');
        expect(repo.skips, [false, true]);
        expect(app.active.outcomes['sex-a'], ExerciseOutcome.skipped);
        expect(app.active.currentId, 'sex-row');
        expect(app.router.state.uri.path, '/app/workout-log');
        await app.close();
      });
    }

    testWidgets('no half warning means one call', (tester) async {
      final repo = _FakeRepo([_row('a', 'Bench Press')]);
      final app = await _open(tester, repo);
      await app.tap(_button);
      await app.tap('Skip');
      await app.tap('Skip');
      expect(repo.skips, [false]);
      expect(app.router.state.uri.path, '/app/workout-summary');
      await app.close();
    });

    testWidgets('skip_needs_confirm false skips straight away', (
      tester,
    ) async {
      final repo = _repo(
        _row('a', 'Bench Press')..['skip_needs_confirm'] = false,
      );
      final app = await _open(tester, repo);
      await app.tap(_button);
      await app.tap('Skip');
      expect(repo.skips, [false]);
      await app.close();
    });
  });
}
