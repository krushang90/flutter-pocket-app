import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../catalog/data/catalog_providers.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../equipment/data/home_equipment_catalog.dart';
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
    this.remindersLoaded = false,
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

  /// True once On/Off and the usual time come from the backend.
  final bool remindersLoaded;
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
    bool? remindersLoaded,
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
      remindersLoaded: remindersLoaded ?? this.remindersLoaded,
      weightUnit: weightUnit ?? this.weightUnit,
      sessionMinutes: sessionMinutes ?? this.sessionMinutes,
      setRestSeconds: setRestSeconds ?? this.setRestSeconds,
      exerciseRestSeconds: exerciseRestSeconds ?? this.exerciseRestSeconds,
      dontShowAgainIds: dontShowAgainIds ?? this.dontShowAgainIds,
    );
  }

  static Final9Prefs fromRuntimePayload(Map<String, dynamic> payload) {
    final r = payload['runtime'] is Map
        ? Map<String, dynamic>.from(payload['runtime'] as Map)
        : payload;
    final goals = r['goals'];
    final goalRaw = goals is List && goals.isNotEmpty
        ? '${goals.first}'
        : '${r['goal'] ?? ''}';
    final injuriesRaw = r['injuries'];
    final injuries = injuriesRaw is List
        ? [
            for (final e in injuriesRaw) '$e'.trim(),
          ].where((s) => s.isNotEmpty).toList()
        : <String>[];
    final medicalRaw = r['medical_problems'];
    final medical = medicalRaw is List
        ? [
            for (final e in medicalRaw) '$e'.trim(),
          ].where((s) => s.isNotEmpty).toList()
        : <String>[];
    return Final9Prefs(
      goal: goalLabelFromApi(goalRaw),
      injuries: injuries.isEmpty ? const ['None'] : injuries,
      planType: '${r['plan_type'] ?? 'full_body'}',
      medicalProblems: medical,
      medicalConsent: r['medical_consent'] != false,
      cardioEnabled: r['cardio_enabled'] != false,
      outdoorCardioEnabled: r['outdoor_cardio_enabled'] != false,
      proWorkoutEnabled: r['pro_workout_enabled'] != false,
      safetyWarningEnabled: r['safety_warning_enabled'] != false,
      reminderEnabled: r['reminder_enabled'] != false,
      reminderHour: _asInt(r['reminder_hour'], 6),
      reminderMinute: _asInt(r['reminder_minute'], 30),
      weightUnit: '${r['weight_unit'] ?? 'kg'}',
      sessionMinutes: _asInt(r['session_minutes'], 60),
      setRestSeconds: clampSetRestSeconds(
        _asInt(r['rest_seconds'] ?? r['set_rest_seconds'], setRestSecondsDefault),
      ),
      exerciseRestSeconds: savedExerciseRestSeconds(
        _asInt(r['exercise_rest_seconds'], exerciseRestSecondsDefault),
      ),
    );
  }

  /// `GET /members/me/settings`. The runtime has no reminder fields.
  Final9Prefs withReminderSettings(Map<String, dynamic> payload) {
    final s = payload['settings'] is Map ? payload['settings'] as Map : payload;
    if (s['reminders_on'] is! bool) return this;
    final time = RegExp(r'^(\d{1,2}):(\d{2})')
        .firstMatch('${s['reminder_usual_time'] ?? ''}');
    return copyWith(
      reminderEnabled: s['reminders_on'] == true,
      reminderHour: time == null ? null : int.parse(time.group(1)!),
      reminderMinute: time == null ? null : int.parse(time.group(2)!),
      remindersLoaded: true,
    );
  }

  static int _asInt(Object? v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse('$v') ?? fallback;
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
  const Final9PrefsUi({
    required this.prefs,
    this.dirty = false,
    this.ready = false,
    this.loadFailed = false,
    this.healthDirty = false,
  });

  final Final9Prefs prefs;
  final bool dirty;
  final bool ready;
  final bool loadFailed;
  final bool healthDirty;

  Final9PrefsUi copyWith({
    Final9Prefs? prefs,
    bool? dirty,
    bool? ready,
    bool? loadFailed,
    bool? healthDirty,
  }) {
    return Final9PrefsUi(
      prefs: prefs ?? this.prefs,
      dirty: dirty ?? this.dirty,
      ready: ready ?? this.ready,
      loadFailed: loadFailed ?? this.loadFailed,
      healthDirty: healthDirty ?? this.healthDirty,
    );
  }
}

class Final9PrefsStore {
  Final9PrefsStore(this._repo);

  final PocketMemberRepository _repo;

  Future<Final9Prefs> load() async {
    try {
      final runtime = await _repo.fetchRuntime();
      var prefs = Final9Prefs.fromRuntimePayload(runtime);
      try {
        prefs = prefs.withReminderSettings(await _repo.fetchMemberSettings());
      } catch (_) {}
      try {
        final ds = await _repo.memberApi.fetchDontShow();
        final items = ds['items'] ?? ds['exercise_ids'] ?? ds['ids'];
        if (items is List) {
          prefs = prefs.copyWith(
            dontShowAgainIds: [
              for (final e in items)
                '${e is Map ? (e['exercise_id'] ?? '') : (e ?? '')}'.trim(),
            ].where((s) => s.isNotEmpty).toList(),
          );
        }
      } catch (_) {}
      return prefs;
    } catch (e) {
      throw ApiFailure(
        memberFacingLoadError(e),
        endpoint: '/members/me/runtime',
      );
    }
  }

  Future<void> save(Final9Prefs prefs) async {
    await persistPlanSettings(prefs);
  }

  /// Persist goal, duration, and toggles on the profile. Runtime PUT drops these.
  Future<void> persistPlanSettings(Final9Prefs prefs) async {
    await _repo.updateProfile({
      'goal': goalApiFromLabel(prefs.goal),
      'session_duration_min': prefs.sessionMinutes,
      'cardio_extra_on': prefs.cardioEnabled,
      'pro_workout_on': prefs.proWorkoutEnabled,
      'outdoor_cardio_on': prefs.outdoorCardioEnabled,
    });
  }
}

String memberFacingLoadError(Object e) {
  if (e is ApiFailure) return e.message;
  return 'Could not load your plan settings. Try again.';
}

final final9PrefsStoreProvider = Provider<Final9PrefsStore>((ref) {
  return Final9PrefsStore(ref.watch(pocketMemberRepositoryProvider));
});

class Final9PrefsController extends Notifier<Final9PrefsUi> {
  Timer? _runtimeTimer;
  Final9Prefs? _pendingRuntime;
  String? _lastExperience;
  String? _lastTrainPlace;
  bool? _lastHasStrength;
  Map<String, int> _lastMinima = const {};

  @override
  Final9PrefsUi build() {
    ref.onDispose(() {
      _runtimeTimer?.cancel();
    });
    Future.microtask(_hydrate);
    return const Final9PrefsUi(prefs: Final9Prefs());
  }

  Future<void> _hydrate() async {
    await retryLoad();
  }

  Future<bool> retryLoad() async {
    final store = ref.read(final9PrefsStoreProvider);
    Final9Prefs? loaded;
    try {
      loaded = await store.load();
    } catch (_) {
      try {
        loaded = await store.load();
      } catch (_) {
        if (!state.dirty) {
          state = state.copyWith(loadFailed: true, ready: true);
        } else {
          state = state.copyWith(loadFailed: true);
        }
        return false;
      }
    }
    if (state.dirty) {
      state = state.copyWith(loadFailed: false, ready: true);
      return true;
    }
    state = Final9PrefsUi(prefs: loaded, dirty: false, ready: true);
    return true;
  }

  void cancelPendingSync() {
    _runtimeTimer?.cancel();
    _runtimeTimer = null;
    _pendingRuntime = null;
  }

  void _scheduleRuntimeSync(Final9Prefs next) {
    _pendingRuntime = next;
    _runtimeTimer?.cancel();
    _runtimeTimer = Timer(const Duration(milliseconds: 700), () async {
      final prefs = _pendingRuntime;
      if (prefs == null) return;
      _pendingRuntime = null;
      if (state.loadFailed) return;
      try {
        await ref.read(final9PrefsStoreProvider).persistPlanSettings(prefs);
      } catch (_) {}
    });
  }

  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async {
    state = state.copyWith(
      prefs: next,
      dirty: markDirty || state.dirty,
      ready: true,
      healthDirty: markHealthDirty || state.healthDirty,
    );
    _scheduleRuntimeSync(next);
  }

  Future<String?> patchExplicit(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async {
    _runtimeTimer?.cancel();
    _pendingRuntime = null;
    state = state.copyWith(
      prefs: next,
      dirty: markDirty || state.dirty,
      ready: true,
      healthDirty: markHealthDirty || state.healthDirty,
    );
    if (state.loadFailed) {
      return 'Could not load your plan settings. Try again.';
    }
    try {
      await ref.read(final9PrefsStoreProvider).persistPlanSettings(next);
      return null;
    } on ApiFailure catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  /// Saves On/Off and the usual time. False, with nothing changed, when the
  /// backend did not take it.
  Future<bool> saveReminder({
    bool? on,
    int? hour,
    int? minute,
    Final9Prefs? base,
  }) async {
    final before = state.prefs;
    final next = (base ?? before).copyWith(
      reminderEnabled: on,
      reminderHour: hour,
      reminderMinute: minute,
      remindersLoaded: true,
    );
    await patch(next, markDirty: false);
    String two(int n) => n.toString().padLeft(2, '0');
    try {
      await ref.read(pocketMemberRepositoryProvider).putMemberSettings({
        'reminders_on': next.reminderEnabled,
        'reminder_usual_time':
            '${two(next.reminderHour)}:${two(next.reminderMinute)}:00',
      });
      return true;
    } catch (_) {
      state = state.copyWith(
        prefs: state.prefs.copyWith(
          reminderEnabled: before.reminderEnabled,
          reminderHour: before.reminderHour,
          reminderMinute: before.reminderMinute,
          remindersLoaded: before.remindersLoaded,
        ),
      );
      return false;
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
    final rawMinutes = duration is num
        ? duration.toInt()
        : int.tryParse('$duration') ?? state.prefs.sessionMinutes;
    final snap = await _durationSnapContext();
    if (state.dirty) return;
    final nextMinutes = snapPlanSetupDuration(
      rawMinutes,
      goal: nextGoal,
      experience: snap.experience,
      trainPlace: snap.trainPlace,
      hasStrengthEquipment: snap.hasStrengthEquipment,
      minima: snap.minima,
    );
    final nextCardio = _asBool(plan['cardio_extra_on']);
    final nextPro = _asBool(plan['pro_on'] ?? plan['pro_workout_on']);
    final nextOutdoor = await _outdoorCardioFromNest();
    if (state.dirty) return;
    if (nextType == state.prefs.planType &&
        nextGoal == state.prefs.goal &&
        nextMinutes == state.prefs.sessionMinutes &&
        (nextCardio == null || nextCardio == state.prefs.cardioEnabled) &&
        (nextPro == null || nextPro == state.prefs.proWorkoutEnabled) &&
        (nextOutdoor == null ||
            nextOutdoor == state.prefs.outdoorCardioEnabled)) {
      return;
    }
    final next = state.prefs.copyWith(
      planType: nextType,
      goal: nextGoal,
      sessionMinutes: nextMinutes,
      cardioEnabled: nextCardio ?? state.prefs.cardioEnabled,
      outdoorCardioEnabled: nextOutdoor ?? state.prefs.outdoorCardioEnabled,
      proWorkoutEnabled: nextPro ?? state.prefs.proWorkoutEnabled,
    );
    state = state.copyWith(prefs: next, dirty: false, ready: true);
  }

  Future<({
    String experience,
    String trainPlace,
    bool hasStrengthEquipment,
    Map<String, int> minima,
  })> _durationSnapContext() async {
    var experience = _lastExperience ?? '';
    var trainPlace = _lastTrainPlace ?? '';
    var hasStrength = _lastHasStrength ?? false;
    var minima = _lastMinima.isNotEmpty
        ? _lastMinima
        : (ref.read(catalogOptionsProvider).value?.durationMinima ??
            const <String, int>{});
    try {
      final repo = ref.read(pocketMemberRepositoryProvider);
      final nested = memberProfileMap(await repo.fetchProfile());
      final nextExperience =
          '${nested['experience_level'] ?? nested['experience'] ?? ''}'.trim();
      final nextPlace =
          '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? ''}'
              .trim();
      if (nextExperience.isNotEmpty) experience = nextExperience;
      if (nextPlace.isNotEmpty) trainPlace = nextPlace;
      final equipment = await repo.fetchEquipment();
      final rows = equipment['equipment'];
      final liveIds = <String>[
        if (rows is List)
          for (final row in rows.whereType<Map>())
            if (row['selected'] == true)
              '${row['equipment_item_id'] ?? row['id'] ?? ''}',
      ].where((id) => id.trim().isNotEmpty).toList();
      hasStrength = trainPlace != 'none' && equipmentListHasStrength(liveIds);
      _lastExperience = experience;
      _lastTrainPlace = trainPlace;
      _lastHasStrength = hasStrength;
    } catch (_) {}
    try {
      final fetched =
          (await ref.read(catalogRepositoryProvider).fetchOptions()).durationMinima;
      if (fetched.isNotEmpty) {
        minima = fetched;
        _lastMinima = fetched;
      }
    } catch (_) {}
    return (
      experience: experience.isEmpty ? 'intermediate' : experience,
      trainPlace: trainPlace.isEmpty ? 'gym' : trainPlace,
      hasStrengthEquipment: hasStrength,
      minima: minima,
    );
  }

  Future<bool?> _outdoorCardioFromNest() async {
    try {
      final repo = ref.read(pocketMemberRepositoryProvider);
      final nested = memberProfileMap(await repo.fetchProfile());
      final fromProfile = _asBool(nested['outdoor_cardio_on']);
      if (fromProfile != null) return fromProfile;
      final runtime = await repo.fetchRuntime();
      final row = runtime['runtime'] is Map
          ? Map<String, dynamic>.from(runtime['runtime'] as Map)
          : runtime;
      return _asBool(row['outdoor_cardio_enabled'] ?? row['outdoor_cardio_on']);
    } catch (_) {
      return null;
    }
  }

  bool? _asBool(Object? value) {
    if (value is bool) return value;
    if (value == null) return null;
    final raw = '$value'.trim().toLowerCase();
    if (raw == 'true' || raw == '1') return true;
    if (raw == 'false' || raw == '0') return false;
    return null;
  }

  Future<void> hydrateHealthFromNest({bool force = false}) async {
    if (!force && state.healthDirty) return;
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
      if (!force && state.healthDirty) return;
      final next = state.prefs.copyWith(
        injuries: injuryNames.isEmpty ? const ['None'] : injuryNames,
        medicalProblems: medicalNames,
        medicalConsent: consent,
      );
      state = state.copyWith(
        prefs: next,
        dirty: state.dirty,
        ready: true,
        healthDirty: force ? false : state.healthDirty,
      );
    } catch (_) {}
  }
}

final final9PrefsProvider =
    NotifierProvider<Final9PrefsController, Final9PrefsUi>(
  Final9PrefsController.new,
);
