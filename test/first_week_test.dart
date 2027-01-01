import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/app/app.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/core/storage/token_store.dart';
import 'package:pocket_app/core/theme/app_theme.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/domain/plan_calendar.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/home/presentation/miss_day_prompt.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_ready_view.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Days 1 to [workouts] are workouts, the rest are rest days.
List<Map<String, dynamic>> _plan([int workouts = 5]) => [
      for (var i = 1; i <= 7; i++)
        {
          'id': 'd$i',
          'day_index': i,
          'is_rest': i > workouts,
          'session_kind': i > workouts ? 'rest' : 'core_equip',
          'muscle_codes': i > workouts ? <String>[] : ['chest'],
          'workout_plan_exercises': [
            if (i <= workouts)
              {'id': 'pe$i', 'exercise_name': 'Move $i', 'sets': 3, 'reps_max': 10},
          ],
        },
    ];

/// Plan day number, or "rest" / "before".
String _slot(String date, String startsOn, {int workouts = 5}) {
  final days = _plan(workouts);
  final slot = planSlotFor(
    DateTime.parse(date),
    days: days,
    startsOn: parsePlanDate(startsOn),
  );
  return switch (slot.kind) {
    PlanSlotKind.beforePlan => 'before',
    PlanSlotKind.rest => 'rest',
    PlanSlotKind.workout => '${days[slot.dayIndex!]['day_index']}',
  };
}

List<String> _slots(String startsOn, List<String> dates, {int workouts = 5}) =>
    [for (final d in dates) _slot('2027-01-$d', startsOn, workouts: workouts)];

class _Tokens implements TokenStore {
  @override
  Future<String?> readToken() async => 'live-token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements MemberApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements PocketMemberRepository {
  _Repo({
    required this.today,
    this.startsOn,
    this.week = const [],
    this.calendar = const [],
    this.session,
    this.refuseMiss = false,
  });

  Map<String, dynamic> today;
  final String? startsOn;
  final List<Map<String, dynamic>> week;
  final List<Map<String, dynamic>> calendar;
  final Map<String, dynamic>? session;
  final bool refuseMiss;
  final answers = <(int, bool)>[];

  @override
  final MemberApi memberApi = _Api();

  @override
  final ApiClient api = ApiClient(tokenStore: _Tokens());

  @override
  Future<Map<String, dynamic>> fetchProfile() async =>
      {'id': 'm1', 'full_name': 'Rahul', 'training_place': 'gym'};

  @override
  Future<Map<String, dynamic>> fetchPlans() async => {
        'plan': {
          'id': 'p1',
          'plan_kind': 'guided',
          'starts_on': startsOn,
        },
        'days': _plan(),
      };

  @override
  Future<Map<String, dynamic>> fetchTodaySession() async => {
        'session': session,
        'today': today,
      };

  @override
  Future<Map<String, dynamic>> fetchWeekSessions() async => {'days': week};

  @override
  Future<Map<String, dynamic>> fetchProgress({String range = 'month'}) async => {
        'progress': {'calendar': calendar},
      };

  @override
  Future<Map<String, dynamic>> fetchStats({String range = 'week'}) async => {};

  @override
  Future<Map<String, dynamic>> fetchRuntime() async => {};

  @override
  Future<Map<String, dynamic>> fetchContent() async => {};

  @override
  Future<Map<String, dynamic>> fetchNotifications() async => {'items': const []};

  @override
  Future<Map<String, dynamic>> resolveMissDay({
    required int dayIndex,
    required bool shift,
  }) async {
    answers.add((dayIndex, shift));
    if (refuseMiss) {
      throw ApiFailure('No shift this week.', statusCode: 400);
    }
    today = {...today, 'missed_day_index': null, 'due_plan_day_id': 'd$dayIndex', 'plan_day_id': 'd$dayIndex', 'due_day_index': dayIndex};
    return {'ok': true, 'shifts_used': shift ? 1 : 0};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.authenticated);

  @override
  Future<void> bootstrap() async {}
}

class _Prefs extends Final9PrefsController {
  @override
  Final9PrefsUi build() =>
      const Final9PrefsUi(prefs: Final9Prefs(), ready: true);

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async => state = Final9PrefsUi(prefs: next, ready: true);

  @override
  Future<void> hydrateHealthFromNest({bool force = false}) async {}

  @override
  Future<void> hydratePlanFromNest(Map<String, dynamic>? plan) async {}
}

class _Ui extends PocketUiController {
  _Ui(this.pending);

  final int? pending;

  @override
  PocketUiState build() => PocketUiState(pendingRepeatDay: pending);

  @override
  Future<void> hydrateFromNest() async {}

  @override
  Future<void> patch(PocketUiState next) async => state = next;
}

class _NoSession extends WorkoutSessionController {
  @override
  WorkoutSessionUi build() => const WorkoutSessionUi();

  @override
  Future<void> bootstrap() async {}
}

/// `today` as Nest sends it. [due] is the plan day number, null on a rest day.
Map<String, dynamic> _today(
  String date, {
  required int? due,
  String? startsOn,
  bool firstWeek = false,
  int? missed,
  bool canShift = false,
}) {
  final weekday = DateTime.parse(date).weekday;
  return {
    'calendar_date': date,
    'day_index': weekday,
    'weekday': weekday,
    'starts_on': startsOn,
    'first_week': firstWeek,
    'before_plan': false,
    'due_day_index': due,
    'due_plan_day_id': 'd${due ?? weekday}',
    'plan_day_id': 'd${due ?? weekday}',
    'is_rest': due == null,
    'can_start': due != null,
    'missed_day_index': missed,
    'can_shift': canShift,
  };
}

ProviderContainer _container(_Repo repo, {int? pending}) {
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      memberApiProvider.overrideWithValue(repo.memberApi),
      pocketMemberRepositoryProvider.overrideWithValue(repo),
      authControllerProvider.overrideWith(_Auth.new),
      final9PrefsProvider.overrideWith(_Prefs.new),
      pocketUiProvider.overrideWith(() => _Ui(pending)),
      workoutSessionProvider.overrideWith(_NoSession.new),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<GoRouter> _open(
  WidgetTester tester,
  ProviderContainer container,
  String path,
) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = container.read(routerProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await _settle(tester);
  router.go(path);
  await _settle(tester);
  return router;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}

void main() {
  group('first week, same as Nest', () {
    test('Thursday start', () {
      // Mon 4 to Sun 10, then the next Monday and Saturday.
      expect(
        _slots('2027-01-07', ['04', '05', '06', '07', '08', '09', '10', '11', '16']),
        ['before', 'before', 'before', '1', '2', '3', 'rest', '1', 'rest'],
      );
    });

    test('Tuesday start uses Saturday, Sunday is rest', () {
      expect(
        _slots('2027-01-05', ['04', '05', '08', '09', '10', '11']),
        ['before', '1', '4', '5', 'rest', '1'],
      );
    });

    test('rest when the workouts run out', () {
      expect(
        _slots('2027-01-05', ['05', '06', '07', '08', '09'], workouts: 3),
        ['1', '2', '3', 'rest', 'rest'],
      );
    });

    test('Saturday and Sunday starts', () {
      expect(_slots('2027-01-09', ['08', '09', '10', '11']),
          ['before', '1', 'rest', '1']);
      expect(_slots('2027-01-10', ['09', '10', '11']), ['before', 'rest', '1']);
    });

    test('Monday start is a normal week', () {
      expect(_slots('2027-01-04', ['03', '04', '08', '09', '10']),
          ['before', '1', '5', 'rest', 'rest']);
      expect(inSpecialFirstWeek(DateTime.utc(2027, 1, 4), DateTime(2027, 1, 6)),
          isFalse);
    });

    test('a moved day moves the rest of that week only', () {
      final days = _plan();
      // Wednesday the 13th does Day 2.
      String at(int d) {
        final slot = planSlotFor(
          DateTime(2027, 1, d),
          days: days,
          startsOn: DateTime.utc(2027, 1, 4),
          today: DateTime(2027, 1, 13),
          todayIndex: 1,
        );
        return slot.isWorkout ? '${days[slot.dayIndex!]['day_index']}' : 'rest';
      }

      expect([for (final d in [14, 15, 16, 17, 18]) at(d)],
          ['3', '4', '5', 'rest', '1']);
    });
  });

  group('today', () {
    test('plan day ids come first, then the due day, never the weekday', () {
      final days = _plan();
      int pick(Map<String, dynamic> today) =>
          resolveTodayPlanIndex(days, {'day_index': 4, ...today});
      expect(pick({'due_plan_day_id': 'd1', 'plan_day_id': 'd2'}), 0);
      expect(pick({'plan_day_id': 'd2', 'due_day_index': 3}), 1);
      expect(pick({'due_day_index': 3}), 2);
    });

    test('an older backend keeps the calendar weekday', () {
      expect(
        resolveTodayPlanIndex(
            _plan(), {'day_index': 4, 'calendar_date': '2027-01-07'}),
        3,
      );
    });

    test('missed Friday: Saturday is Day 3 and can start', () async {
      final c = _container(_Repo(
        startsOn: '2027-01-07',
        today: _today('2027-01-09',
            due: 3, startsOn: '2027-01-07', firstWeek: true),
      ));
      final data = await c.read(memberDashboardProvider.future);
      expect(data.todayDayIndex, 2);
      expect(data.isRestDay, isFalse);
      expect(data.canStartWorkout, isTrue);
      expect(data.exercises.single['name'], 'Move 3');
    });

    test('a finished moved day stays today, Nest already points ahead', () async {
      final c = _container(_Repo(
        startsOn: '2027-01-04',
        today: {..._today('2027-01-13', due: 3), 'can_start': false},
        session: {
          'id': 's1',
          'plan_id': 'p1',
          'plan_day_id': 'd2',
          'status': 'completed',
          'calendar_date': '2027-01-13',
        },
      ));
      final data = await c.read(memberDashboardProvider.future);
      expect(data.todayDayIndex, 1);
    });
  });

  group('miss question', () {
    test('only when Nest asks', () {
      expect(missedDayToAsk(_today('2027-01-13', due: 2, missed: 2, canShift: true)), 2);
      expect(missedDayToAsk(_today('2027-01-13', due: 2, missed: 2)), isNull);
      expect(missedDayToAsk(_today('2027-01-07', due: 1, canShift: true)), isNull);
      expect(
        missedDayToAsk(_today('2027-01-08',
            due: 2, missed: 1, canShift: true, firstWeek: true)),
        isNull,
      );
    });

    testWidgets('login after a mid-week generate: no popup, old day cleared',
        (tester) async {
      final repo = _Repo(
        startsOn: '2027-01-07',
        today: _today('2027-01-07',
            due: 1, startsOn: '2027-01-07', firstWeek: true),
      );
      final c = _container(repo, pending: 1);
      await _open(tester, c, '/app/home');
      expect(find.textContaining('You missed Day'), findsNothing);
      expect(c.read(pocketUiProvider).pendingRepeatDay, isNull);
      expect(find.text('TODAY · DAY 1 OF 5'), findsOneWidget);
      expect(repo.answers, isEmpty);
      await _close(tester);
    });

    testWidgets('Monday start: the question comes and Yes moves the day',
        (tester) async {
      final repo = _Repo(
        startsOn: '2027-01-04',
        today: _today('2027-01-05',
            due: 1, startsOn: '2027-01-04', missed: 1, canShift: true),
      );
      final c = _container(repo);
      await _open(tester, c, '/app/home');
      expect(find.textContaining('You missed Day 1'), findsOneWidget);
      await tester.tap(find.text('Yes, do Day 1'));
      await _settle(tester);
      expect(repo.answers, [(1, true)]);
      expect(c.read(pocketUiProvider).weekShiftsUsed, 1);
      expect(find.text('TODAY · DAY 1 OF 5'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('a refused answer uses no shift', (tester) async {
      final repo = _Repo(
        startsOn: '2027-01-04',
        today: _today('2027-01-05',
            due: 1, startsOn: '2027-01-04', missed: 1, canShift: true),
        refuseMiss: true,
      );
      final c = _container(repo);
      await _open(tester, c, '/app/home');
      await tester.tap(find.text('Yes, do Day 1'));
      await _settle(tester);
      expect(c.read(pocketUiProvider).weekShiftsUsed, 0);
      await _close(tester);
    });
  });

  group('screens', () {
    _Repo thursday(String date, int? due) => _Repo(
          startsOn: '2027-01-07',
          today: _today(date, due: due, startsOn: '2027-01-07', firstWeek: true),
          week: [
            for (var i = 1; i <= 7; i++)
              {
                'date': '2027-01-${'${3 + i}'.padLeft(2, '0')}',
                'weekday': i,
                // Nest sends coming workouts as rest.
                'status': i < 4 ? 'before_plan' : 'rest',
              },
          ],
        );

    testWidgets('Workout on Thursday: Day 1, Saturday open, Sunday rest',
        (tester) async {
      await _open(tester, _container(thursday('2027-01-07', 1)), '/app/workout');
      expect(find.textContaining('DAY 1 OF 5'), findsOneWidget);
      expect(find.text('Mon – Wed · Before your plan'), findsOneWidget);
      expect(find.text('BEFORE'), findsNWidgets(3));
      expect(find.text('REST'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('Home on the first Sunday is a rest day', (tester) async {
      await _open(tester, _container(thursday('2027-01-10', null)), '/app/home');
      expect(find.text('TODAY · REST DAY'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('day detail: before the plan, Saturday and next Monday',
        (tester) async {
      final router = await _open(
          tester, _container(thursday('2027-01-07', 1)), '/app/home');
      Future<void> day(String iso) async {
        router.go('/app/home');
        await _settle(tester);
        router.push('/app/day-detail', extra: <String, dynamic>{'date': iso});
        await _settle(tester);
      }

      await day('2027-01-05');
      expect(find.text('Before your plan'), findsOneWidget);
      expect(find.textContaining('starts on Thu, 7 Jan'), findsOneWidget);
      await day('2027-01-09');
      expect(find.textContaining('Day 3 · '), findsOneWidget);
      await day('2027-01-10');
      expect(find.text('Rest day'), findsOneWidget);
      await day('2027-01-11');
      expect(find.textContaining('Day 1 · '), findsOneWidget);
      await _close(tester);
    });

    testWidgets('week plan marks the due day, not the weekday', (tester) async {
      await _open(tester, _container(thursday('2027-01-07', 1)), '/app/week-plan');
      final badge = tester.getCenter(find.text('Today')).dy;
      expect((badge - tester.getCenter(find.text('Day 1')).dy).abs(), lessThan(40));
      await _close(tester);
    });

    testWidgets('Home calendar: before the plan is not missed or rest',
        (tester) async {
      final now = DateTime.now();
      String iso(int d) => planDateIso(DateTime(now.year, now.month, d));
      final repo = thursday('2027-01-07', 1);
      final c = _container(_Repo(
        startsOn: repo.startsOn,
        today: repo.today,
        calendar: [
          {'date': iso(1), 'status': 'before_plan'},
          {'date': iso(2), 'status': 'before_plan'},
          {'date': iso(3), 'status': 'open'},
        ],
      ));
      await _open(tester, c, '/app/home');
      final cells = tester
          .widgetList<CanvasDayCircle>(find.byType(CanvasDayCircle))
          .toList();
      expect([cells[0].status, cells[1].status],
          everyElement(CanvasDayStatus.beforePlan));
      for (final label in ['Missed', 'Rest']) {
        final box = find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first;
        expect(find.descendant(of: box, matching: find.text('0')), findsOneWidget,
            reason: label);
      }
      await _close(tester);
    });

    test('Plan Ready names the real first week', () async {
      final data = await _container(thursday('2027-01-07', 1))
          .read(memberDashboardProvider.future);
      expect(planReadyFirstWeek(data),
          [(weekday: 4, day: 1), (weekday: 5, day: 2), (weekday: 6, day: 3)]);
      final monday = await _container(_Repo(
        startsOn: '2027-01-04',
        today: _today('2027-01-04', due: 1, startsOn: '2027-01-04'),
      )).read(memberDashboardProvider.future);
      expect(planReadyFirstWeek(monday), isNull);
    });
  });
}
