import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../data/pocket_member_repository.dart';
import '../domain/plan_calendar.dart';

class MemberDashboard {
  const MemberDashboard({
    required this.stats,
    required this.runtime,
    required this.exercises,
    required this.profile,
    required this.planDays,
    required this.todayDayIndex,
    required this.streak,
    required this.weekBars,
    this.contentTip,
    this.content = const {},
    this.todaySession,
    this.hasActivePlan = false,
    this.activePlan = const {},
    this.today = const {},
    this.weekDays = const [],
    this.calendarDays = const [],
    this.isRestDay = false,
    this.canStartWorkout = false,
    this.welcomeBack = false,
    this.daysAway = 0,
  });

  final Map<String, dynamic> stats;
  final Map<String, dynamic> runtime;
  final List<Map<String, dynamic>> exercises;
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> planDays;
  final int todayDayIndex;
  final int streak;
  final List<double> weekBars;
  /// Optional tip/copy from `GET /home-gym/content` (null if 404/empty).
  final String? contentTip;
  final Map<String, String> content;
  final Map<String, dynamic>? todaySession;
  final bool hasActivePlan;
  final Map<String, dynamic> activePlan;
  final Map<String, dynamic> today;
  final List<Map<String, dynamic>> weekDays;
  final List<Map<String, dynamic>> calendarDays;
  final bool isRestDay;
  final bool canStartWorkout;
  final bool welcomeBack;
  final int daysAway;

  /// The day the plan was generated. Null from an older backend.
  DateTime? get startsOn =>
      parsePlanDate(activePlan['starts_on']) ?? parsePlanDate(today['starts_on']);

  /// The backend's date (India), else the phone's.
  DateTime get todayDate =>
      parsePlanDate(today['calendar_date']) ?? planDate(DateTime.now());

  bool get isFirstWeek => today['first_week'] is bool
      ? today['first_week'] == true
      : inSpecialFirstWeek(startsOn, todayDate);

  bool get isBeforePlan => today['before_plan'] is bool
      ? today['before_plan'] == true
      : hasActivePlan &&
          startsOn != null &&
          todayDate.isBefore(startsOn!);

  /// What the plan has on [date]. Today is the backend's answer.
  PlanSlot slotFor(DateTime date) {
    final workoutToday = !isBeforePlan && !isRestDay && planDays.isNotEmpty;
    if (planDate(date) == todayDate) {
      if (isBeforePlan) return PlanSlot.beforePlan;
      return workoutToday
          ? PlanSlot(PlanSlotKind.workout, todayDayIndex)
          : const PlanSlot(PlanSlotKind.rest);
    }
    return planSlotFor(
      date,
      days: planDays,
      startsOn: startsOn,
      today: todayDate,
      todayIndex: workoutToday ? todayDayIndex : null,
    );
  }
}

final memberDashboardProvider =
    AsyncNotifierProvider<MemberDashboardController, MemberDashboard>(
  MemberDashboardController.new,
);

class MemberDashboardController extends AsyncNotifier<MemberDashboard> {
  DateTime? _loadedAt;
  static const _ttl = Duration(seconds: 25);

  @override
  Future<MemberDashboard> build() => _load();

  Future<MemberDashboard> _load() async {
    final repo = ref.read(pocketMemberRepositoryProvider);
    // Profile is required; stats/runtime/content/session may 404.
    final profile = await repo.fetchProfile();

    Future<Map<String, dynamic>> soft404(
      Future<Map<String, dynamic>> Function() call, {
      bool anyErrorEmpty = false,
    }) async {
      try {
        return await call();
      } on ApiFailure catch (e) {
        if (e.statusCode == 404 || anyErrorEmpty) return {};
        rethrow;
      } catch (_) {
        if (anyErrorEmpty) return {};
        rethrow;
      }
    }

    // Plans: surface real errors (do not swallow as {}); 404 → empty ok.
    final optional = await Future.wait([
      soft404(
        () => repo.fetchStats(range: ref.read(pocketUiProvider).statsRange),
        anyErrorEmpty: true,
      ),
      soft404(repo.fetchRuntime, anyErrorEmpty: true),
      soft404(repo.fetchContent, anyErrorEmpty: true),
      soft404(repo.fetchPlans),
      soft404(repo.fetchTodaySession, anyErrorEmpty: true),
      soft404(repo.fetchWeekSessions, anyErrorEmpty: true),
      soft404(() => repo.fetchProgress(range: 'month'), anyErrorEmpty: true),
    ]);

    final stats = optional[0];
    final runtime = optional[1];
    final content = optional[2];
    try {
      await ref.read(pocketUiProvider.notifier).hydrateFromNest();
    } catch (_) {}
    try {
      await ref.read(final9PrefsProvider.notifier).hydrateHealthFromNest();
    } catch (_) {}
    final plans = optional[3];
    try {
      await ref.read(final9PrefsProvider.notifier).hydratePlanFromNest(
            extractPlanMap(plans),
          );
    } catch (_) {}
    final todaySession = optional[4];
    final weekSessions = optional[5];
    final progress = optional[6];
    // Plan days come only from GET /plans/active. Week payload is calendar dots.
    var days = extractPlanDays(plans);
    final activePlan = extractPlanMap(plans) ?? const <String, dynamic>{};
    final hasPlan = activePlan.isNotEmpty ||
        days.isNotEmpty ||
        (plans['plan'] is Map);
    final today = todaySession['today'] is Map
        ? Map<String, dynamic>.from(todaySession['today'] as Map)
        : <String, dynamic>{};
    final weekDays = [
      for (final raw in (weekSessions['days'] is List
          ? weekSessions['days'] as List
          : const []))
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    final progressMap = progress['progress'] is Map
        ? Map<String, dynamic>.from(progress['progress'] as Map)
        : progress;
    final calendarDays = [
      for (final raw in (progressMap['calendar'] is List
          ? progressMap['calendar'] as List
          : const []))
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    final startsOn =
        parsePlanDate(activePlan['starts_on']) ?? parsePlanDate(today['starts_on']);
    var dayIndex = resolveTodayPlanIndex(days, today, startsOn: startsOn);
    // The backend knows first weeks and moved days; the saved plan day does not.
    final isRest = today['is_rest'] is bool
        ? today['is_rest'] == true
        : days.isNotEmpty && planDayIsRest(days[dayIndex]);
    final sessionMap = todaySession['session'] is Map
        ? Map<String, dynamic>.from(todaySession['session'] as Map)
        : null;
    final activePlanId =
        '${extractPlanMap(plans)?['id'] ?? today['plan_id'] ?? ''}'.trim();
    final sessionOnActivePlan = sessionMatchesActivePlan(
      sessionMap,
      activePlanId,
    );
    final restLocked = hasPlan && isRest && today['can_start'] != true;
    final sessionDate = '${sessionMap?['calendar_date'] ?? ''}';
    final todayDate = '${today['calendar_date'] ?? ''}';
    final sessionIsToday = sessionMap != null &&
        sessionOnActivePlan &&
        (sessionDate.isEmpty ||
            todayDate.isEmpty ||
            sessionDate.startsWith(todayDate) ||
            todayDate.startsWith(sessionDate));
    final sessionStatus = '${sessionMap?['status'] ?? ''}'.toLowerCase();
    if (sessionIsToday &&
        (sessionStatus == 'completed' || sessionStatus == 'closed')) {
      // After a finished workout the backend may already point at the next one.
      final doneId = '${sessionMap['plan_day_id'] ?? ''}'.trim();
      final done = doneId.isEmpty
          ? -1
          : days.indexWhere((day) => '${day['id'] ?? ''}' == doneId);
      if (done >= 0) dayIndex = done;
    }
    var exercises = <Map<String, dynamic>>[];
    if (!restLocked && sessionMap != null && sessionIsToday) {
      final fromSession = extractExercises(todaySession, dayIndex: dayIndex);
      final fromPlan = extractExercises(plans, dayIndex: dayIndex);
      final status = '${sessionMap['status'] ?? ''}'.toLowerCase();
      final inProgress =
          status.contains('progress') || status == 'started' || status == 'in_progress';
      final finished =
          status == 'completed' || status == 'closed';
      exercises = fromSession;
      if (!inProgress && !finished && fromPlan.length > fromSession.length) {
        final sessionBlocks = {
          for (final e in fromSession)
            '${e['block'] ?? e['plan_block'] ?? ''}'.toLowerCase(),
        };
        final planBlocks = {
          for (final e in fromPlan)
            '${e['block'] ?? e['plan_block'] ?? ''}'.toLowerCase(),
        };
        if (planBlocks.contains('core') && !sessionBlocks.contains('core')) {
          exercises = fromPlan;
        } else if (fromSession.isEmpty && fromPlan.isNotEmpty) {
          exercises = fromPlan;
        }
      }
    }
    if (!restLocked && exercises.isEmpty && today['exercises'] is List) {
      exercises = extractExercises(
        <String, dynamic>{
          'session': <String, dynamic>{},
          'exercises': today['exercises'],
        },
        dayIndex: dayIndex,
      );
    }
    final finishedToday = sessionMap != null &&
        sessionIsToday &&
        ('${sessionMap['status'] ?? ''}'.toLowerCase() == 'completed' ||
            '${sessionMap['status'] ?? ''}'.toLowerCase() == 'closed');
    if (exercises.isEmpty && !isRest && !finishedToday) {
      exercises = extractExercises(plans, dayIndex: dayIndex);
    }
    final medicalHold = today['medical_hold'] == true;
    final membershipEnded = today['membership_ended'] == true ||
        profile['membership_ended'] == true;
    final canStart = !restLocked &&
        !medicalHold &&
        !membershipEnded &&
        (today.containsKey('can_start')
            ? today['can_start'] == true
            : (hasPlan && !isRest && exercises.isNotEmpty));
    _loadedAt = DateTime.now();
    return MemberDashboard(
      stats: stats,
      runtime: runtime,
      exercises: exercises,
      profile: profile,
      planDays: days,
      todayDayIndex: dayIndex,
      streak: streakFromStats(stats),
      weekBars: weekBarsFromStats(stats),
      contentTip: tipFromContent(content),
      content: contentMapFromPayload(content),
      todaySession: sessionOnActivePlan ? sessionMap : null,
      hasActivePlan: hasPlan,
      activePlan: activePlan,
      today: today,
      weekDays: weekDays,
      calendarDays: calendarDays,
      isRestDay: hasPlan && isRest,
      canStartWorkout: canStart,
      welcomeBack: today['welcome_back'] == true,
      daysAway: today['days_away'] is num ? (today['days_away'] as num).toInt() : 0,
    );
  }

  bool get isFresh {
    final at = _loadedAt;
    return at != null &&
        DateTime.now().difference(at) < _ttl &&
        state.hasValue;
  }

  /// Skip the 8-call bundle when Home already loaded a recent dashboard.
  Future<void> refreshIfStale() async {
    if (isFresh) return;
    await refresh();
  }

  Future<void> refresh() async {
    // Keep previous data visible (no full-screen flicker) while refreshing.
    state = await AsyncValue.guard(_load);
  }
}

const _sessionKindNames = {
  'core',
  'equipment',
  'core_equip',
  'rest',
  'floor',
};

String _titleMuscle(String code) {
  final cleaned = code.trim().replaceAll('_', ' ');
  if (cleaned.isEmpty) return '';
  return cleaned
      .split(RegExp(r'\s+'))
      .map((part) => part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

List<String> _dayMuscleCodes(Map<String, dynamic>? day) {
  if (day == null) return const [];
  final codes = <String>[];
  final rawMuscles = day['workout_plan_day_muscles'] ?? day['muscles'];
  if (rawMuscles is List) {
    for (final row in rawMuscles) {
      if (row is Map) {
        final code = '${row['muscle_code'] ?? row['code'] ?? ''}'.trim();
        if (code.isNotEmpty) codes.add(code);
      } else {
        final code = '$row'.trim();
        if (code.isNotEmpty) codes.add(code);
      }
    }
  }
  if (codes.isEmpty && day['muscle_codes'] is List) {
    for (final row in day['muscle_codes'] as List) {
      final code = '$row'.trim();
      if (code.isNotEmpty) codes.add(code);
    }
  }
  return codes;
}

int planDayNumber(Map<String, dynamic>? day, {int fallbackIndex = 0}) {
  final n = day?['day_index'];
  if (n is num && n.toInt() > 0) return n.toInt();
  final parsed = int.tryParse('$n');
  if (parsed != null && parsed > 0) return parsed;
  return fallbackIndex + 1;
}

String _pdfMuscleName(String code) {
  switch (code.trim().toLowerCase()) {
    case 'traps_neck':
      return 'Traps & Neck';
    case 'lower_back':
      return 'Lower Back';
    default:
      return _titleMuscle(code);
  }
}

String _pdfSessionPrefix(String kind) {
  switch (kind.trim().toLowerCase()) {
    case 'core_equip':
      return 'Core + Equip.';
    case 'equipment':
      return 'Equip.';
    case 'core':
      return 'Core';
    case 'floor':
      return 'Floor Work';
    default:
      return '';
  }
}

String planDayFocus(Map<String, dynamic>? day, {String fallback = 'Workout'}) {
  final muscles = _dayMuscleCodes(day);
  final names = muscles.map(_pdfMuscleName).where((s) => s.isNotEmpty).join(' + ');
  final prefix = _pdfSessionPrefix('${day?['session_kind'] ?? ''}');
  if (names.isNotEmpty && prefix.isNotEmpty) {
    return '$prefix ($names)';
  }
  if (names.isNotEmpty) return names;
  final raw = '${day?['name'] ?? day?['title'] ?? ''}'.trim();
  if (raw.isEmpty) return fallback;
  final cut = raw.indexOf('·');
  final focus = cut >= 0 && cut < raw.length - 1
      ? raw.substring(cut + 1).trim()
      : raw;
  if (focus.isEmpty || _sessionKindNames.contains(focus.toLowerCase())) {
    return fallback;
  }
  return focus;
}

String todayWorkoutSubtitle({
  required int minutes,
  required List<Map<String, dynamic>> exercises,
  required bool cardioEnabled,
  required bool proWorkoutEnabled,
  Map<String, dynamic>? plan,
  Map<String, dynamic>? profile,
}) {
  var strength = 0;
  var hasCardio = false;
  var hasPro = false;
  var proCount = 0;
  for (final raw in exercises) {
    final block = '${raw['block'] ?? raw['category'] ?? raw['plan_block'] ?? ''}'
        .toLowerCase();
    if (block.contains('cardio')) {
      hasCardio = true;
      continue;
    }
    if (block.contains('pro')) {
      hasPro = true;
      proCount += 1;
      continue;
    }
    strength += 1;
  }
  final planCardio = plan?['cardio_extra_on'];
  final planPro = plan?['pro_workout_on'];
  final profileCardio = profile?['cardio_extra_on'];
  final profilePro = profile?['pro_workout_on'];
  final showCardio = cardioEnabled &&
      hasCardio &&
      planCardio != false &&
      profileCardio != false;
  final showPro =
      proWorkoutEnabled && hasPro && planPro != false && profilePro != false;
  final cardio = showCardio ? ' · + 15 min cardio' : '';
  var stretchSec = 0;
  if (showPro) {
    for (final raw in exercises) {
      final block = '${raw['block'] ?? raw['category'] ?? raw['plan_block'] ?? ''}'
          .toLowerCase();
      if (!block.contains('pro')) continue;
      final sec = raw['hold_seconds'] ?? raw['plan_hold_seconds'] ?? 30;
      stretchSec += sec is num ? sec.round() : int.tryParse('$sec') ?? 30;
    }
  }
  final stretchClock = stretchSec <= 0
      ? ''
      : ' (${stretchSec ~/ 60} min ${stretchSec % 60} s)';
  final pro = showPro ? ' · + $proCount stretches$stretchClock' : '';
  return '$minutes min · $strength exercises$cardio$pro';
}

int livePlanMinutes(Map<String, dynamic>? plan, int fallback) {
  final raw = plan?['duration_min'] ?? plan?['session_duration_min'];
  if (raw is num && raw.toInt() > 0) return raw.toInt();
  return int.tryParse('$raw') ?? fallback;
}

final equipmentListProvider =
    AsyncNotifierProvider<EquipmentListController, List<Map<String, dynamic>>>(
  EquipmentListController.new,
);

class EquipmentListController
    extends AsyncNotifier<List<Map<String, dynamic>>> {
  @override
  Future<List<Map<String, dynamic>>> build() => _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final data = await ref.read(pocketMemberRepositoryProvider).fetchEquipment();
    final list = data['equipment'];
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<void> refresh() async {
    // Keep previous ticks visible while reloading.
    state = await AsyncValue.guard(_load);
  }

  Future<void> add(
    String name, {
    String category = 'general',
    String? notes,
  }) async {
    await ref.read(pocketMemberRepositoryProvider).addEquipment(
          name: name,
          category: category,
          notes: notes,
        );
    await refresh();
  }

  Future<void> remove(String id) async {
    await ref.read(pocketMemberRepositoryProvider).deleteEquipment(id);
    await refresh();
  }

  Future<void> replaceAll(
    List<Map<String, dynamic>> rows, {
    String? place,
  }) async {
    final previous = state;
    try {
      await ref
          .read(pocketMemberRepositoryProvider)
          .replaceEquipment(rows, place: place);
      state = AsyncData(await _load());
    } catch (e, st) {
      state = previous.hasValue ? previous : AsyncError(e, st);
      rethrow;
    }
  }
}

Map<String, String> contentMapFromPayload(Map<String, dynamic> content) {
  final nested = content['content'];
  final map = nested is Map
      ? Map<String, dynamic>.from(nested)
      : Map<String, dynamic>.from(content);
  final items = content['items'];
  if (items is List) {
    for (final row in items.whereType<Map>()) {
      final key = '${row['key'] ?? ''}'.trim();
      final body = '${row['body'] ?? ''}'.trim();
      if (key.isNotEmpty && body.isNotEmpty) map[key] = body;
    }
  }
  return {
    for (final e in map.entries)
      if (e.value is! Map &&
          e.value is! List &&
          '${e.value}'.trim().isNotEmpty)
        e.key: '${e.value}'.trim(),
  };
}

String contentCopy(
  Map<String, String> content,
  String key,
  String fallback,
) {
  final value = content[key]?.trim();
  if (value != null && value.isNotEmpty) return value;
  return fallback;
}

/// Maps Nest plan-generate failures to `app_content` when keys exist.
String planGenerateMemberError(
  Object? error,
  Map<String, String> content, [
  String fallback = 'Could not build your plan. Try again.',
]) {
  final apiMsg = memberFacingError(error, fallback);
  if (error is! ApiFailure) return apiMsg;
  final lower = error.message.toLowerCase();
  final code = (error.code ?? '').toLowerCase();
  String? key;
  if (lower.contains('medical') ||
      lower.contains('doctor') ||
      code.contains('medical')) {
    key = 'plan.error.heart_consent';
  } else if (lower.contains('3 plans in a row') ||
      lower.contains('cannot stay for 3')) {
    key = 'plan.error.rule_26';
  } else if (lower.contains('pro workout')) {
    key = 'plan.error.pro_required';
  } else if (lower.contains('equipment %')) {
    key = 'plan.error.equip_pct';
  } else if (lower.contains('cardio is enabled')) {
    key = 'plan.error.cardio_missing';
  } else if (lower.contains('at least') && lower.contains('minute')) {
    key = 'plan.error.duration_min';
  } else if (lower.contains('full body') && lower.contains('fat')) {
    key = 'plan.error.fat_loss_full_body';
  } else if (lower.contains('injury') || lower.contains('leave out')) {
    key = 'plan.error.injury_pool';
  } else if (lower.contains('consent tick') || lower.contains('custom plan requires')) {
    return 'Custom Plan needs your consent. Open Plan Setup → your Custom plan → tick Replace consent, then generate again.';
  } else if (lower.contains('longer than 90%') ||
      lower.contains('packs too few')) {
    return 'This session time cannot fit the plan. Choose a longer duration and try again.';
  } else if (lower.contains('does not cover') ||
      (lower.contains('missing') && lower.contains('equipment and core'))) {
    return 'The plan could not cover every muscle for that day. Check My Equipment and try again.';
  } else if (lower.contains('not listed for day') ||
      lower.contains('targets a muscle')) {
    return 'The plan picked an exercise for the wrong muscle. Try generating again.';
  } else if (lower.contains('same cardio') ||
      lower.contains('different cardio') ||
      lower.contains('treadmill cannot')) {
    return 'Cardio could not be placed for the week. Check your cardio equipment and try again.';
  } else if (lower.contains('60% new')) {
    return 'A new plan needs more unused exercises. Try generating again.';
  }
  if (key != null) {
    final mapped = contentCopy(content, key, '');
    if (mapped.isNotEmpty) return mapped;
  }
  return apiMsg;
}

/// Splits Nest `medical.consent` into sheet body + tick label.
({String body, String tickLabel}) medicalConsentParts(
  Map<String, String> content,
) {
  const tickFallback = 'My doctor has cleared me to exercise.';
  final full = contentCopy(
    content,
    'medical.consent',
    'You selected a medical condition. Please check with your doctor before exercising. $tickFallback',
  );
  final idx = full.indexOf(tickFallback);
  if (idx > 0) {
    return (
      body: full.substring(0, idx).trim(),
      tickLabel: full.substring(idx).trim(),
    );
  }
  return (body: full, tickLabel: tickFallback);
}

String customConsentBody(Map<String, String> content) {
  final raw = contentCopy(
    content,
    'custom.consent',
    'You designed this plan yourself. Please make sure it suits your health and fitness; use it at your own risk.',
  );
  return raw.replaceAll(RegExp(r'\s*I agree\s*$', caseSensitive: false), '').trim();
}

String equipmentSaveBlurb(
  Map<String, String> content,
  String addedName,
) {
  final keep = contentCopy(
    content,
    'equipment.save.keep',
    'Keep my plan. New equipment joins your next plan.',
  );
  final now = contentCopy(
    content,
    'equipment.save.new',
    'New plan now. Pocket rebuilds your plan with the updated list.',
  );
  final name = addedName.trim().isEmpty ? 'equipment' : addedName.trim();
  return '$keep ($name). $now';
}

String? tipFromContent(Map<String, dynamic> content) {
  final nested = content['content'];
  final map = nested is Map
      ? Map<String, dynamic>.from(nested)
      : content;
  final homeTip = map['home.tip'] ?? map['tip'];
  if (homeTip is String && homeTip.trim().isNotEmpty) return homeTip.trim();
  for (final key in ['tip', 'tips', 'message', 'headline', 'body', 'copy']) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (value is List && value.isNotEmpty) {
      final first = value.first;
      if (first is String && first.trim().isNotEmpty) return first.trim();
      if (first is Map) {
        final text = '${first['text'] ?? first['title'] ?? ''}'.trim();
        if (text.isNotEmpty) return text;
      }
    }
  }
  return null;
}
