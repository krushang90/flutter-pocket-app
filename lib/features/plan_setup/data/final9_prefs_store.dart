import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../workout/domain/exercise_timer.dart';
import 'home_profile_options.dart';
import 'medical_copy.dart';

class Final9Prefs {
  const Final9Prefs({
    this.goal = 'Stay Fit',
    this.injuries = const ['None'],
    this.planType = 'full_body',
    this.medicalProblems = const [],
    this.medicalConsent = true,
    this.cardioEnabled = true,
    this.outdoorCardioEnabled = true,
    this.proWorkoutEnabled = true,
    this.safetyWarningEnabled = true,
    this.reminderEnabled = true,
    this.reminderHour = 6,
    this.reminderMinute = 30,
    this.weightUnit = 'kg',
    this.sessionMinutes = 60,
    this.setRestSeconds = setRestSecondsDefault,
    this.exerciseRestSeconds = exerciseRestSecondsDefault,
    this.dontShowAgainIds = const [],
  });

  final String goal;
  final List<String> injuries;
  final String planType;
  final List<String> medicalProblems;
  final bool medicalConsent;
  final bool cardioEnabled;
  final bool outdoorCardioEnabled;
  final bool proWorkoutEnabled;
  final bool safetyWarningEnabled;
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;
  final String weightUnit;
  final int sessionMinutes;
  final int setRestSeconds;
  final int exerciseRestSeconds;
  final List<String> dontShowAgainIds;

  String get reminderTime =>
      '${reminderHour.toString().padLeft(2, '0')}:${reminderMinute.toString().padLeft(2, '0')}';

  Final9Prefs copyWith({
    String? goal,
    List<String>? injuries,
    String? planType,
    List<String>? medicalProblems,
    bool? medicalConsent,
    bool? cardioEnabled,
    bool? outdoorCardioEnabled,
    bool? proWorkoutEnabled,
    bool? safetyWarningEnabled,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    String? weightUnit,
    int? sessionMinutes,
    int? setRestSeconds,
    int? exerciseRestSeconds,
    List<String>? dontShowAgainIds,
  }) {
    return Final9Prefs(
      goal: goal ?? this.goal,
      injuries: injuries ?? this.injuries,
      planType: planType ?? this.planType,
      medicalProblems: medicalProblems ?? this.medicalProblems,
      medicalConsent: medicalConsent ?? this.medicalConsent,
      cardioEnabled: cardioEnabled ?? this.cardioEnabled,
      outdoorCardioEnabled: outdoorCardioEnabled ?? this.outdoorCardioEnabled,
      proWorkoutEnabled: proWorkoutEnabled ?? this.proWorkoutEnabled,
      safetyWarningEnabled: safetyWarningEnabled ?? this.safetyWarningEnabled,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      weightUnit: weightUnit ?? this.weightUnit,
      sessionMinutes: sessionMinutes ?? this.sessionMinutes,
      setRestSeconds: setRestSeconds ?? this.setRestSeconds,
      exerciseRestSeconds: exerciseRestSeconds ?? this.exerciseRestSeconds,
      dontShowAgainIds: dontShowAgainIds ?? this.dontShowAgainIds,
    );
  }

  Map<String, dynamic> toRuntimePatch() => {
        'goal': goal,
        'goals': [goalApiFromLabel(goal)],
        'injuries': injuries.where((i) => i != 'None').toList(),
        'plan_type': planType,
        'medical_problems': medicalProblems,
        'medical_consent': medicalConsent,
        'cardio_enabled': cardioEnabled,
        'outdoor_cardio_enabled': outdoorCardioEnabled,
        'pro_workout_enabled': proWorkoutEnabled,
        'safety_warning_enabled': safetyWarningEnabled,
        'reminder_enabled': reminderEnabled,
        'reminder_hour': reminderHour,
        'reminder_minute': reminderMinute,
        'weight_unit': weightUnit,
        'session_minutes': sessionMinutes,
        'rest_seconds': setRestSeconds,
        'exercise_rest_seconds': exerciseRestSeconds,
      };
}

class Final9PrefsUi {
  const Final9PrefsUi({required this.prefs, this.dirty = false, this.ready = false});

  final Final9Prefs prefs;
  final bool dirty;
  final bool ready;

  Final9PrefsUi copyWith({Final9Prefs? prefs, bool? dirty, bool? ready}) {
    return Final9PrefsUi(
      prefs: prefs ?? this.prefs,
      dirty: dirty ?? this.dirty,
      ready: ready ?? this.ready,
    );
  }
}

abstract final class Final9PrefsKeys {
  static const prefix = 'final9_';
  static const goal = '${prefix}goal';
  static const injuries = '${prefix}injuries';
  static const planType = '${prefix}plan_type';
  static const medical = '${prefix}medical';
  static const medicalConsent = '${prefix}medical_consent';
  static const cardio = '${prefix}cardio';
  static const outdoor = '${prefix}outdoor';
  static const stretch = '${prefix}stretch';
  static const safety = '${prefix}safety';
  static const reminder = 'workout_reminders_enabled';
  static const reminderHour = '${prefix}reminder_hour';
  static const reminderMinute = '${prefix}reminder_minute';
  static const weightUnit = '${prefix}weight_unit';
  static const session = '${prefix}session_minutes';
  static const setRest = 'workout_set_rest_seconds';
  static const exerciseRest = 'workout_exercise_rest_seconds';
  static const dontShow = '${prefix}dont_show_again';
}

class Final9PrefsStore {
  Future<Final9Prefs> load() async {
    final p = await SharedPreferences.getInstance();
    final injuries = p.getStringList(Final9PrefsKeys.injuries) ?? const ['None'];
    const canvasReminder = 'workout_reminders_canvas_default';
    var reminderEnabled = p.getBool(Final9PrefsKeys.reminder) ?? true;
    if (p.getBool(canvasReminder) != true) {
      reminderEnabled = true;
      await p.setBool(Final9PrefsKeys.reminder, true);
      await p.setBool(canvasReminder, true);
    }
    return Final9Prefs(
      goal: p.getString(Final9PrefsKeys.goal) ?? 'Stay Fit',
      injuries: injuries.isEmpty ? const ['None'] : injuries,
      planType: p.getString(Final9PrefsKeys.planType) ?? 'full_body',
      medicalProblems: p.getStringList(Final9PrefsKeys.medical) ?? const [],
      medicalConsent: p.getBool(Final9PrefsKeys.medicalConsent) ?? true,
      cardioEnabled: p.getBool(Final9PrefsKeys.cardio) ?? true,
      outdoorCardioEnabled: p.getBool(Final9PrefsKeys.outdoor) ?? true,
      proWorkoutEnabled: p.getBool(Final9PrefsKeys.stretch) ?? true,
      safetyWarningEnabled: p.getBool(Final9PrefsKeys.safety) ?? true,
      reminderEnabled: reminderEnabled,
      reminderHour: p.getInt(Final9PrefsKeys.reminderHour) ?? 6,
      reminderMinute: p.getInt(Final9PrefsKeys.reminderMinute) ?? 30,
      weightUnit: p.getString(Final9PrefsKeys.weightUnit) ?? 'kg',
      sessionMinutes: p.getInt(Final9PrefsKeys.session) ?? 60,
      setRestSeconds: clampSetRestSeconds(
        p.getInt(Final9PrefsKeys.setRest) ?? setRestSecondsDefault,
      ),
      exerciseRestSeconds: clampExerciseRestSeconds(
        p.getInt(Final9PrefsKeys.exerciseRest) ?? exerciseRestSecondsDefault,
      ),
      dontShowAgainIds: p.getStringList(Final9PrefsKeys.dontShow) ?? const [],
    );
  }

  Future<void> save(Final9Prefs prefs) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(Final9PrefsKeys.goal, prefs.goal);
    await p.setStringList(Final9PrefsKeys.injuries, prefs.injuries);
    await p.setString(Final9PrefsKeys.planType, prefs.planType);
    await p.setStringList(Final9PrefsKeys.medical, prefs.medicalProblems);
    await p.setBool(Final9PrefsKeys.medicalConsent, prefs.medicalConsent);
    await p.setBool(Final9PrefsKeys.cardio, prefs.cardioEnabled);
    await p.setBool(Final9PrefsKeys.outdoor, prefs.outdoorCardioEnabled);
    await p.setBool(Final9PrefsKeys.stretch, prefs.proWorkoutEnabled);
    await p.setBool(Final9PrefsKeys.safety, prefs.safetyWarningEnabled);
    await p.setBool(Final9PrefsKeys.reminder, prefs.reminderEnabled);
    await p.setInt(Final9PrefsKeys.reminderHour, prefs.reminderHour);
    await p.setInt(Final9PrefsKeys.reminderMinute, prefs.reminderMinute);
    await p.setString(Final9PrefsKeys.weightUnit, prefs.weightUnit);
    await p.setInt(Final9PrefsKeys.session, prefs.sessionMinutes);
    await p.setInt(Final9PrefsKeys.setRest, prefs.setRestSeconds);
    await p.setInt(Final9PrefsKeys.exerciseRest, prefs.exerciseRestSeconds);
    await p.setStringList(Final9PrefsKeys.dontShow, prefs.dontShowAgainIds);
  }
}

final final9PrefsStoreProvider = Provider<Final9PrefsStore>((ref) {
  return Final9PrefsStore();
});

class Final9PrefsController extends Notifier<Final9PrefsUi> {
  Timer? _persistTimer;
  Timer? _runtimeTimer;
  Final9Prefs? _pendingPersist;
  Final9Prefs? _pendingRuntime;

  @override
  Final9PrefsUi build() {
    ref.onDispose(() {
      _persistTimer?.cancel();
      _runtimeTimer?.cancel();
    });
    Future.microtask(_hydrate);
    return const Final9PrefsUi(prefs: Final9Prefs());
  }

  Future<void> _hydrate() async {
    final loaded = await ref.read(final9PrefsStoreProvider).load();
    state = Final9PrefsUi(prefs: loaded, dirty: false, ready: true);
  }

  void _schedulePersist(Final9Prefs next) {
    _pendingPersist = next;
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 350), () async {
      final prefs = _pendingPersist;
      if (prefs == null) return;
      _pendingPersist = null;
      await ref.read(final9PrefsStoreProvider).save(prefs);
    });
  }

  void _scheduleRuntimeSync(Final9Prefs next) {
    _pendingRuntime = next;
    _runtimeTimer?.cancel();
    _runtimeTimer = Timer(const Duration(milliseconds: 700), () async {
      final prefs = _pendingRuntime;
      if (prefs == null) return;
      _pendingRuntime = null;
      try {
        await ref
            .read(pocketMemberRepositoryProvider)
            .updateRuntime(prefs.toRuntimePatch());
      } catch (_) {
        // Local prefs kept; runtime sync best-effort for chip toggles.
      }
    });
  }

  Future<void> patch(Final9Prefs next, {bool markDirty = true}) async {
    state = state.copyWith(prefs: next, dirty: markDirty || state.dirty, ready: true);
    _schedulePersist(next);
    _scheduleRuntimeSync(next);
  }

  /// Explicit save: flush local + runtime now; return error if sync fails.
  Future<String?> patchExplicit(Final9Prefs next, {bool markDirty = true}) async {
    _persistTimer?.cancel();
    _runtimeTimer?.cancel();
    _pendingPersist = null;
    _pendingRuntime = null;
    state = state.copyWith(prefs: next, dirty: markDirty || state.dirty, ready: true);
    await ref.read(final9PrefsStoreProvider).save(next);
    try {
      await ref
          .read(pocketMemberRepositoryProvider)
          .updateRuntime(next.toRuntimePatch());
      return null;
    } on ApiFailure catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  void clearDirty() {
    state = state.copyWith(dirty: false);
  }

  Future<void> clearHiddenExercises() async {
    await patch(state.prefs.copyWith(dontShowAgainIds: const []));
  }

  /// Keep Plan Setup chips and Home badge on the live Nest plan.
  Future<void> hydratePlanFromNest(Map<String, dynamic>? plan) async {
    if (plan == null || plan.isEmpty) return;
    if (state.dirty) return;
    final kind = '${plan['plan_kind'] ?? ''}'.trim().toLowerCase();
    final area = '${plan['area'] ?? plan['plan_type'] ?? ''}'.trim().toLowerCase();
    final nextType = kind == 'custom'
        ? 'custom'
        : kind == 'section4' || area == 'without_equipment'
            ? 'without_equipment'
            : area == 'upper_body' || area == 'lower_body' || area == 'full_body'
                ? area
                : state.prefs.planType;
    final goalCode = '${plan['goal'] ?? ''}'.trim();
    final nextGoal = goalCode.isEmpty
        ? state.prefs.goal
        : goalLabelFromApi(goalCode);
    final duration = plan['duration_min'];
    final nextMinutes = duration is num
        ? duration.toInt()
        : int.tryParse('$duration') ?? state.prefs.sessionMinutes;
    if (nextType == state.prefs.planType &&
        nextGoal == state.prefs.goal &&
        nextMinutes == state.prefs.sessionMinutes) {
      return;
    }
    final next = state.prefs.copyWith(
      planType: nextType,
      goal: nextGoal,
      sessionMinutes: nextMinutes,
    );
    state = state.copyWith(prefs: next, dirty: false, ready: true);
    await ref.read(final9PrefsStoreProvider).save(next);
  }

  /// Source of truth is Nest. Local prefs are a cache after login/dashboard.
  Future<void> hydrateHealthFromNest() async {
    try {
      final repo = ref.read(pocketMemberRepositoryProvider);
      final injuriesPayload = await repo.fetchInjuries();
      final medicalPayload = await repo.fetchMedical();
      final injuryNames = <String>[];
      final injuries = injuriesPayload['injuries'];
      if (injuries is List) {
        for (final row in injuries.whereType<Map>()) {
          final name = nestNameFromRow(row, 'injury_types');
          if (name.isNotEmpty) injuryNames.add(name);
        }
      }
      final medicalNames = <String>[];
      var consent = true;
      final medical = medicalPayload['medical'];
      if (medical is List) {
        for (final row in medical.whereType<Map>()) {
          final name = nestNameFromRow(row, 'medical_problems');
          if (name.isNotEmpty) medicalNames.add(name);
          if (row['consent_at'] == null) consent = false;
        }
      }
      if (medicalPayload['consent'] == false) consent = false;
      if (medicalPayload['medical_hold'] == true) consent = false;
      if (medicalNames.isEmpty) consent = true;
      final next = state.prefs.copyWith(
        injuries: injuryNames.isEmpty ? const ['None'] : injuryNames,
        medicalProblems: medicalNames,
        medicalConsent: consent,
      );
      state = state.copyWith(prefs: next, dirty: false, ready: true);
      await ref.read(final9PrefsStoreProvider).save(next);
    } catch (_) {
      // Keep last local cache if Nest is unreachable.
    }
  }
}

final final9PrefsProvider =
    NotifierProvider<Final9PrefsController, Final9PrefsUi>(
  Final9PrefsController.new,
);
