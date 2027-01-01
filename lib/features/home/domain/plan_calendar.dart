import '../data/pocket_member_repository.dart';

/// Rule 9: which plan day belongs to which date. Same rules as the backend's
/// `first-week.ts`. For today the backend's own answer always wins.
enum PlanSlotKind { beforePlan, rest, workout }

class PlanSlot {
  const PlanSlot(this.kind, [this.dayIndex]);

  static const beforePlan = PlanSlot(PlanSlotKind.beforePlan);

  final PlanSlotKind kind;

  /// Position in `planDays`, if a plan day belongs to the date.
  final int? dayIndex;

  bool get isBeforePlan => kind == PlanSlotKind.beforePlan;
  bool get isRest => kind == PlanSlotKind.rest;
  bool get isWorkout => kind == PlanSlotKind.workout;
}

/// Calendar date without a time. UTC, so a day is always 24 hours.
DateTime planDate(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

/// Reads the `YYYY-MM-DD` at the start of an API value.
DateTime? parsePlanDate(Object? value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch('${value ?? ''}');
  if (match == null) return null;
  return DateTime.utc(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

String planDateIso(DateTime date) => planDate(date).toIso8601String().substring(0, 10);

/// The Sunday that ends the week of [date].
DateTime planWeekSunday(DateTime date) =>
    planDate(date).add(Duration(days: 7 - date.weekday));

/// True for a Tuesday to Saturday or Sunday start, until that week's Sunday.
/// A Monday start is a normal week.
bool inSpecialFirstWeek(DateTime? startsOn, DateTime date) {
  if (startsOn == null || startsOn.weekday == DateTime.monday) return false;
  final day = planDate(date);
  return !day.isBefore(planDate(startsOn)) &&
      !day.isAfter(planWeekSunday(startsOn));
}

int _number(List<Map<String, dynamic>> days, int index) {
  final raw = days[index]['day_index'];
  return (raw is num ? raw.toInt() : int.tryParse('$raw')) ?? index + 1;
}

bool _rest(Map<String, dynamic> day) =>
    day['is_rest'] is bool ? day['is_rest'] == true : planDayIsRest(day);

/// Positions of the workout days, in `day_index` order.
List<int> _workouts(List<Map<String, dynamic>> days) => [
      for (var i = 0; i < days.length; i++)
        if (!_rest(days[i])) i,
    ]..sort((a, b) => _number(days, a).compareTo(_number(days, b)));

PlanSlot _weekdaySlot(List<Map<String, dynamic>> days, int weekday) {
  for (var i = 0; i < days.length; i++) {
    if (_number(days, i) != weekday) continue;
    return PlanSlot(_rest(days[i]) ? PlanSlotKind.rest : PlanSlotKind.workout, i);
  }
  // A weekday the plan does not list is a rest day.
  return const PlanSlot(PlanSlotKind.rest);
}

/// The plan day for any date except today.
///
/// [todayIndex] is today's workout (position in [days]). When it is behind the
/// calendar because a missed day was moved, the rest of the week moves too.
PlanSlot planSlotFor(
  DateTime date, {
  required List<Map<String, dynamic>> days,
  DateTime? startsOn,
  DateTime? today,
  int? todayIndex,
}) {
  final day = planDate(date);
  if (startsOn != null && day.isBefore(planDate(startsOn))) {
    return PlanSlot.beforePlan;
  }
  if (days.isEmpty) return const PlanSlot(PlanSlotKind.rest);
  final workouts = _workouts(days);

  if (inSpecialFirstWeek(startsOn, day)) {
    final weekday = _weekdaySlot(days, day.weekday);
    final rest = PlanSlot(
      PlanSlotKind.rest,
      weekday.isRest ? weekday.dayIndex : null,
    );
    if (day.weekday == DateTime.sunday) return rest;
    // Missed days are not moved, so the calendar days alone decide.
    final nth = day.difference(planDate(startsOn!)).inDays;
    return nth < workouts.length
        ? PlanSlot(PlanSlotKind.workout, workouts[nth])
        : rest;
  }

  final now = today == null ? null : planDate(today);
  if (now != null &&
      todayIndex != null &&
      todayIndex < days.length &&
      day.isAfter(now) &&
      !day.isAfter(planWeekSunday(now)) &&
      !inSpecialFirstWeek(startsOn, now) &&
      _number(days, todayIndex) < now.weekday) {
    var next = workouts.indexOf(todayIndex) + 1;
    for (var d = now.add(const Duration(days: 1));; d = d.add(const Duration(days: 1))) {
      // Never ahead of the calendar.
      final due = next > 0 &&
          next < workouts.length &&
          _number(days, workouts[next]) <= d.weekday;
      if (d == day) {
        return due
            ? PlanSlot(PlanSlotKind.workout, workouts[next])
            : const PlanSlot(PlanSlotKind.rest);
      }
      if (due) next++;
    }
  }
  return _weekdaySlot(days, day.weekday);
}

/// Today's position in [days] from `GET /sessions/today`.
///
/// `today.day_index` is the calendar weekday, never the plan day. The calendar
/// is used only when the backend sends no plan day.
int resolveTodayPlanIndex(
  List<Map<String, dynamic>> days,
  Map<String, dynamic> today, {
  DateTime? startsOn,
  DateTime? now,
}) {
  if (days.isEmpty) return 0;
  for (final key in const ['due_plan_day_id', 'plan_day_id']) {
    final id = '${today[key] ?? ''}'.trim();
    if (id.isEmpty) continue;
    final index = days.indexWhere((day) => '${day['id'] ?? ''}' == id);
    if (index >= 0) return index;
  }
  final due = today['due_day_index'];
  final number = due is num ? due.toInt() : int.tryParse('$due');
  for (var i = 0; number != null && i < days.length; i++) {
    if (_number(days, i) == number) return i;
  }
  final date = parsePlanDate(today['calendar_date']) ?? now ?? DateTime.now();
  return planSlotFor(date, days: days, startsOn: startsOn).dayIndex ??
      (date.weekday - 1).clamp(0, days.length - 1);
}

const _shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String shortWeekday(int weekday) => _shortWeekdays[weekday - 1];

/// "Your plan starts on Thu, 7 Jan."
String planStartsLine(DateTime? startsOn) {
  if (startsOn == null) return 'Your plan has not started yet.';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return 'Your plan starts on ${shortWeekday(startsOn.weekday)}, '
      '${startsOn.day} ${months[startsOn.month - 1]}.';
}
