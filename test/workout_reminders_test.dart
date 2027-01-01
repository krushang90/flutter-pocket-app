import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/core/notifications/workout_reminders.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/home/domain/plan_calendar.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';

final _days = [
  for (var i = 1; i <= 7; i++) {'id': 'd$i', 'day_index': i, 'is_rest': i > 5},
];

/// Thursday the 7th, the day the plan was made.
MemberDashboard _dash({
  Map<String, dynamic> today = const {},
  Map<String, dynamic>? session,
  bool canStart = true,
}) =>
    MemberDashboard(
      stats: const {},
      runtime: const {},
      exercises: const [],
      profile: const {},
      planDays: _days,
      todayDayIndex: 0,
      streak: 0,
      weekBars: const [],
      hasActivePlan: true,
      activePlan: const {'starts_on': '2027-01-07'},
      today: {'calendar_date': '2027-01-07', 'first_week': true, ...today},
      todaySession: session,
      canStartWorkout: canStart,
    );

const _on = Final9Prefs(
  reminderEnabled: true,
  reminderHour: 18,
  reminderMinute: 30,
  remindersLoaded: true,
);
const _ui = PocketUiState(remindersLoaded: true);

List<String> _dates(
  MemberDashboard dash, {
  Final9Prefs prefs = _on,
  PocketUiState ui = _ui,
  DateTime? now,
}) =>
    [
      for (final r in planWorkoutReminders(
        dashboard: dash,
        prefs: prefs,
        ui: ui,
        now: now ?? DateTime(2027, 1, 7, 9),
      ))
        planDateIso(r.at).substring(8),
    ];

class _Scheduler extends WorkoutReminderScheduler {
  final calls = <List<WorkoutReminder>>[];

  @override
  Future<void> replace(List<WorkoutReminder> reminders) async =>
      calls.add(reminders);
}

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.authenticated);

  void leave() => state = const AuthState(status: AuthStatus.unauthenticated);
}

class _Dashboard extends MemberDashboardController {
  @override
  Future<MemberDashboard> build() async {
    loads++;
    return _now();
  }

  static var loads = 0;

  /// Real dates: the sync uses the phone's clock.
  MemberDashboard _now() => MemberDashboard(
        stats: const {},
        runtime: const {},
        exercises: const [],
        profile: const {},
        planDays: _days,
        todayDayIndex: 0,
        streak: 0,
        weekBars: const [],
        hasActivePlan: true,
        today: {'calendar_date': planDateIso(DateTime.now())},
      );
}

class _Prefs extends Final9PrefsController {
  _Prefs(this.prefs);

  final Final9Prefs prefs;

  @override
  Final9PrefsUi build() => Final9PrefsUi(prefs: prefs, ready: true);

  void set(Final9Prefs next) => state = state.copyWith(prefs: next);
}

class _Ui extends PocketUiController {
  @override
  PocketUiState build() => _ui;
}

void main() {
  test('first week: Saturday yes, Sunday no, then Monday to Friday', () {
    expect(_dates(_dash()),
        ['07', '08', '09', '11', '12', '13', '14', '15', '18', '19', '20']);
  });

  test('usual time, own time and Off days', () {
    final list = planWorkoutReminders(
      dashboard: _dash(),
      prefs: _on,
      ui: _ui.copyWith(weekdayTimes: {
        'Thu': 'Usual',
        'Fri': 'Off',
        'Sat': '7:15 AM',
        'Mon': '06:45:00',
      }),
      now: DateTime(2027, 1, 7, 9),
    );
    expect(list[0].at, DateTime(2027, 1, 7, 18, 30));
    expect(list[1].at, DateTime(2027, 1, 9, 7, 15));
    expect(list[1].body, startsWith('Good morning'));
    expect(list[2].at, DateTime(2027, 1, 11, 6, 45));
    expect(list.map((r) => r.id).toSet().length, list.length);
  });

  test('today is left out when it is done, started, locked or past', () {
    final session = {'status': 'completed', 'calendar_date': '2027-01-07'};
    expect(_dates(_dash(session: session, canStart: false)).first, '08');
    expect(_dates(_dash(session: {...session, 'status': 'in_progress'})).first, '08');
    expect(_dates(_dash(canStart: false)).first, '08');
    expect(_dates(_dash(), now: DateTime(2027, 1, 7, 19)).first, '08');
  });

  test('none when off, on medical hold or after the membership', () {
    expect(_dates(_dash(), prefs: _on.copyWith(reminderEnabled: false)), isEmpty);
    expect(_dates(_dash(today: {'medical_hold': true})), isEmpty);
    expect(_dates(_dash(today: {'membership_ended': true})), isEmpty);
    expect(_dates(_dash(today: {'membership_expires_at': '2027-01-08'})),
        ['07', '08']);
    expect(
      _dates(_dash(today: {
        'membership_expires_at': '2027-01-08',
        'membership_auto_renew': true,
      })).length,
      11,
    );
  });

  test('reads On/Off and the usual time from Nest settings', () {
    final prefs = const Final9Prefs().withReminderSettings({
      'settings': {'reminders_on': true, 'reminder_usual_time': '18:05:00'},
    });
    expect([prefs.reminderEnabled, prefs.reminderHour, prefs.reminderMinute],
        [true, 18, 5]);
    expect(prefs.remindersLoaded, isTrue);
    expect(const Final9Prefs().withReminderSettings({}).remindersLoaded, isFalse);
  });

  group('sync', () {
    Future<(ProviderContainer, _Scheduler)> start(
      WidgetTester tester, {
      Final9Prefs prefs = _on,
    }) async {
      _Dashboard.loads = 0;
      final scheduler = _Scheduler();
      final c = ProviderContainer(overrides: [
        workoutReminderSchedulerProvider.overrideWithValue(scheduler),
        authControllerProvider.overrideWith(_Auth.new),
        memberDashboardProvider.overrideWith(_Dashboard.new),
        final9PrefsProvider.overrideWith(() => _Prefs(prefs)),
        pocketUiProvider.overrideWith(_Ui.new),
      ]);
      addTearDown(c.dispose);
      c.listen(workoutReminderSyncProvider, (_, _) {});
      await tester.pump(const Duration(seconds: 1));
      expect(_Dashboard.loads, 0,
          reason: 'the sync must not load member data itself');
      c.listen(authControllerProvider, (_, _) {});
      c.listen(final9PrefsProvider, (_, _) {});
      c.listen(pocketUiProvider, (_, _) {});
      c.listen(memberDashboardProvider, (_, _) {});
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      return (c, scheduler);
    }

    testWidgets('plans once, follows settings, clears on logout', (tester) async {
      final (c, scheduler) = await start(tester);
      expect(scheduler.calls.length, 1);
      expect(scheduler.calls.single, isNotEmpty);

      final prefs = c.read(final9PrefsProvider.notifier) as _Prefs;
      prefs.set(_on.copyWith(reminderHour: 20));
      await tester.pump(const Duration(seconds: 1));
      expect(scheduler.calls.last.first.at.hour, 20);

      (c.read(authControllerProvider.notifier) as _Auth).leave();
      await tester.pump();
      expect(scheduler.calls.last, isEmpty);
      prefs.set(_on);
      await tester.pump(const Duration(seconds: 1));
      expect(scheduler.calls.length, 3);
    });

    testWidgets('unknown settings change nothing on the phone', (tester) async {
      final (_, scheduler) =
          await start(tester, prefs: _on.copyWith(remindersLoaded: false));
      expect(scheduler.calls, isEmpty);
    });
  });
}
