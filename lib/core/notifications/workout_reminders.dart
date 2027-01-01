import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../features/auth/domain/auth_models.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/home/domain/plan_calendar.dart';
import '../../features/home/presentation/member_data_controller.dart';
import '../../features/plan_setup/data/final9_prefs_store.dart';
import '../storage/pocket_ui_store.dart';

/// Days planned ahead. Opening the app plans the next ones.
const reminderDaysAhead = 14;

String reminderPreviewCopy({required int hour, required bool emojis}) {
  final greeting = hour >= 5 && hour < 12
      ? 'Good morning'
      : hour >= 12 && hour < 17
          ? 'Good afternoon'
          : hour >= 17 && hour < 22
              ? 'Good evening'
              : 'Hi';
  final sun = emojis
      ? (hour >= 5 && hour < 12
          ? ' ☀️'
          : hour >= 12 && hour < 17
              ? ' 🌤️'
              : hour >= 17 && hour < 22
                  ? ' 🌙'
                  : ' 👋')
      : '';
  return '$greeting$sun · Time for your workout.';
}

class WorkoutReminder {
  const WorkoutReminder({required this.at, required this.body});

  /// Phone time.
  final DateTime at;
  final String body;

  /// One per date, for example 20270109.
  int get id => at.year * 10000 + at.month * 100 + at.day;

  @override
  String toString() => '${at.toIso8601String()} $body';
}

/// One reminder per workout day, on the same days as the backend's plan.
List<WorkoutReminder> planWorkoutReminders({
  required MemberDashboard dashboard,
  required Final9Prefs prefs,
  required PocketUiState ui,
  required DateTime now,
}) {
  final today = dashboard.today;
  Object? membership(String key) => today[key] ?? dashboard.profile[key];
  if (!prefs.reminderEnabled ||
      !dashboard.hasActivePlan ||
      today['medical_hold'] == true ||
      membership('membership_ended') == true) {
    return const [];
  }
  final lastDay = membership('membership_auto_renew') == true
      ? null
      : parsePlanDate(membership('membership_expires_at'));
  final session = dashboard.todaySession;
  final trainedToday = session != null &&
      (parsePlanDate(session['calendar_date']) ?? dashboard.todayDate) ==
          dashboard.todayDate;

  final out = <WorkoutReminder>[];
  for (var i = 0; i < reminderDaysAhead; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final date = planDate(day);
    if (lastDay != null && date.isAfter(lastDay)) break;
    if (!dashboard.slotFor(date).isWorkout) continue;
    // Started or finished already, or the backend does not allow a start.
    if (date == dashboard.todayDate &&
        (trainedToday || !dashboard.canStartWorkout)) {
      continue;
    }
    final own = ui.weekdayTimes[shortWeekday(day.weekday)] ?? 'Usual';
    if (own == 'Off') continue;
    final time = RegExp(r'^(\d{2}):(\d{2})').firstMatch(nestReminderTime(own) ?? '');
    final hour = time == null ? prefs.reminderHour : int.parse(time.group(1)!);
    final minute = time == null ? prefs.reminderMinute : int.parse(time.group(2)!);
    final at = DateTime(day.year, day.month, day.day, hour, minute);
    if (!at.isAfter(now)) continue;
    out.add(
      WorkoutReminder(
        at: at,
        body: reminderPreviewCopy(hour: hour, emojis: ui.reminderEmojis),
      ),
    );
  }
  return out;
}

/// Hands reminders to the phone. They are the app's only phone notifications,
/// so replacing them clears everything first.
class WorkoutReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_pocket'),
          // The app asks when the member turns reminders on.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );

  Future<void> replace(List<WorkoutReminder> reminders) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    await _init();
    await _plugin.cancelAll();
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: 'Workout reminder',
        body: reminder.body,
        // An exact moment, so the zone name is not needed.
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'workout_reminders',
            'Workout reminders',
            channelDescription: 'Reminders on your workout days',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        // Exact alarms need a special permission. Without it Android may show
        // a reminder up to about an hour late.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}

final workoutReminderSchedulerProvider =
    Provider<WorkoutReminderScheduler>((_) => WorkoutReminderScheduler());

/// Keeps the phone's reminders equal to the plan and the settings. The
/// listeners are weak, so this never loads member data by itself.
final workoutReminderSyncProvider = Provider<void>((ref) {
  Timer? timer;
  Future<void> queue = Future.value();
  String? applied;

  Future<void> apply() async {
    final status = ref.read(authControllerProvider).status;
    final List<WorkoutReminder> next;
    if (status == AuthStatus.unauthenticated) {
      next = const [];
    } else {
      if (status != AuthStatus.authenticated) return;
      final async = ref.read(memberDashboardProvider);
      final dashboard = async.value;
      final prefs = ref.read(final9PrefsProvider).prefs;
      final ui = ref.read(pocketUiProvider);
      // After a failed load keep what the phone already has.
      if (dashboard == null ||
          async.isLoading ||
          async.hasError ||
          dashboard.today.isEmpty ||
          !prefs.remindersLoaded ||
          !ui.remindersLoaded) {
        return;
      }
      next = planWorkoutReminders(
        dashboard: dashboard,
        prefs: prefs,
        ui: ui,
        now: DateTime.now(),
      );
    }
    final key = '$next';
    if (key == applied) return;
    try {
      await ref.read(workoutReminderSchedulerProvider).replace(next);
      applied = key;
    } catch (e) {
      applied = null;
      debugPrint('Workout reminders were not updated: $e');
    }
  }

  void run() => queue = queue.then((_) => ref.mounted ? apply() : null);

  void soon() {
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 400), run);
  }

  ref.onDispose(() => timer?.cancel());
  ref.listen(authControllerProvider.select((auth) => auth.status), (_, status) {
    if (status == AuthStatus.unauthenticated) {
      timer?.cancel();
      run();
    } else {
      soon();
    }
  }, weak: true);
  ref.listen(memberDashboardProvider, (_, _) => soon(), weak: true);
  ref.listen(final9PrefsProvider, (_, _) => soon(), weak: true);
  ref.listen(pocketUiProvider, (_, _) => soon(), weak: true);
});
