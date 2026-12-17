import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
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
    // Profile is required; stats/runtime/content may 404 — parallelize the rest.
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

    final optional = await Future.wait([
      soft404(repo.fetchStats),
      soft404(repo.fetchRuntime),
      soft404(repo.fetchContent, anyErrorEmpty: true),
      soft404(repo.fetchPlans, anyErrorEmpty: true),
    ]);

    final stats = optional[0];
    final runtime = optional[1];
    final content = optional[2];
    final plans = optional[3];
    var merged = {...runtime, ...plans};
    var days = extractPlanDays(merged);
    var dayIndex = days.isEmpty
        ? 0
        : (DateTime.now().weekday - 1) % days.length;
    var exercises = extractExercises(merged, dayIndex: dayIndex);
    if (exercises.isEmpty) {
      try {
        final workout = await repo.fetchHomeAppWorkout();
        merged = {...merged, ...workout};
        days = extractPlanDays(merged);
        dayIndex = days.isEmpty
            ? 0
            : (DateTime.now().weekday - 1) % days.length;
        exercises = extractExercises(merged, dayIndex: dayIndex);
        if (exercises.isEmpty && workout['exercises'] is List) {
          exercises = (workout['exercises'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      } catch (_) {
        // Workout alias optional.
      }
    }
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
    );
  }

  Future<void> refresh() async {
    // Keep previous data visible (no full-screen flicker) while refreshing.
    state = await AsyncValue.guard(_load);
  }
}

String planDayFocus(Map<String, dynamic>? day, {String fallback = 'Legs + Abs'}) {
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

  Future<void> replaceAll(List<Map<String, dynamic>> rows) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(pocketMemberRepositoryProvider).replaceEquipment(rows);
      return _load();
    });
  }
}

String? tipFromContent(Map<String, dynamic> content) {
  final nested = content['content'];
  final map = nested is Map
      ? Map<String, dynamic>.from(nested)
      : content;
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
