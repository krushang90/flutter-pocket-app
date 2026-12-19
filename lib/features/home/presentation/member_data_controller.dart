import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../data/pocket_member_repository.dart';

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
    this.today = const {},
    this.weekDays = const [],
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
  final Map<String, dynamic> today;
  final List<Map<String, dynamic>> weekDays;
  final bool isRestDay;
  final bool canStartWorkout;
  final bool welcomeBack;
  final int daysAway;
}

final memberDashboardProvider =
    AsyncNotifierProvider<MemberDashboardController, MemberDashboard>(
  MemberDashboardController.new,
);

class MemberDashboardController extends AsyncNotifier<MemberDashboard> {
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
    ]);

    final stats = optional[0];
    final runtime = optional[1];
    final content = optional[2];
    try {
      await ref.read(pocketUiProvider.notifier).hydrateFromNest();
    } catch (_) {}
    final plans = optional[3];
    final todaySession = optional[4];
    final weekSessions = optional[5];
    // Plan days come only from GET /plans/active. Week payload is calendar dots.
    var days = extractPlanDays(plans);
    final hasPlan = extractPlanMap(plans) != null ||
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
    final nestDayIndex = today['day_index'];
    final calendarIdx = nestDayIndex is num
        ? nestDayIndex.toInt() - 1
        : DateTime.now().weekday - 1;
    var dayIndex = days.isEmpty ? 0 : calendarIdx.clamp(0, days.length - 1);
    final isRest = today['is_rest'] == true ||
        (days.isNotEmpty && planDayIsRest(days[dayIndex]));
    final sessionMap = todaySession['session'] is Map
        ? Map<String, dynamic>.from(todaySession['session'] as Map)
        : null;
    final restLocked = hasPlan && isRest && today['can_start'] != true;
    final sessionDate = '${sessionMap?['calendar_date'] ?? ''}';
    final todayDate = '${today['calendar_date'] ?? ''}';
    final sessionIsToday = sessionMap != null &&
        (sessionDate.isEmpty ||
            todayDate.isEmpty ||
            sessionDate.startsWith(todayDate) ||
            todayDate.startsWith(sessionDate));
    var exercises = <Map<String, dynamic>>[];
    if (!restLocked && sessionMap != null && sessionIsToday) {
      exercises = extractExercises(todaySession, dayIndex: dayIndex);
    }
    if (!restLocked && exercises.isEmpty && today['exercises'] is List) {
      exercises = [
        for (final raw in today['exercises'] as List)
          if (raw is Map) Map<String, dynamic>.from(raw),
      ];
    }
    if (exercises.isEmpty && !isRest) {
      exercises = extractExercises(plans, dayIndex: dayIndex);
    }
    final canStart = !restLocked &&
        (today['can_start'] == true ||
            (hasPlan && !isRest && exercises.isNotEmpty));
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
      todaySession: sessionMap,
      hasActivePlan: hasPlan,
      today: today,
      weekDays: weekDays,
      isRestDay: hasPlan && isRest,
      canStartWorkout: canStart,
      welcomeBack: today['welcome_back'] == true,
      daysAway: today['days_away'] is num ? (today['days_away'] as num).toInt() : 0,
    );
  }

  Future<void> refresh() async {
    // Keep previous data visible (no full-screen flicker) while refreshing.
    state = await AsyncValue.guard(_load);
  }
}

String planDayFocus(Map<String, dynamic>? day, {String fallback = 'Workout'}) {
  final raw = '${day?['name'] ?? day?['title'] ?? ''}'.trim();
  if (raw.isEmpty) return fallback;
  final cut = raw.indexOf('·');
  if (cut >= 0 && cut < raw.length - 1) {
    final focus = raw.substring(cut + 1).trim();
    if (focus.isNotEmpty) return focus;
  }
  return raw;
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
    state = const AsyncLoading();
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
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(pocketMemberRepositoryProvider)
          .replaceEquipment(rows, place: place);
      return _load();
    });
  }
}

Map<String, String> contentMapFromPayload(Map<String, dynamic> content) {
  final nested = content['content'];
  final map = nested is Map
      ? Map<String, dynamic>.from(nested)
      : content;
  return {
    for (final e in map.entries)
      if ('${e.value}'.trim().isNotEmpty) '${e.key}': '${e.value}'.trim(),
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
