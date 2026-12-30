import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../auth/data/mock_auth.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../data/session_store.dart';
import '../domain/active_session.dart';
import '../domain/exercise_timer.dart';

class WorkoutSessionUi {
  const WorkoutSessionUi({
    this.session,
    this.rest,
    this.setRestSec = setRestSecondsDefault,
    this.exerciseRestSec = exerciseRestSecondsDefault,
    this.lastSwapFromId,
    this.lastSwapToId,
  });

  final ActiveSession? session;
  final RestUi? rest;
  final int setRestSec;
  final int exerciseRestSec;
  final String? lastSwapFromId;
  final String? lastSwapToId;

  bool get isResting => rest != null && rest!.remainingSec() > 0;

  WorkoutSessionUi copyWith({
    ActiveSession? session,
    bool clearSession = false,
    RestUi? rest,
    bool clearRest = false,
    int? setRestSec,
    int? exerciseRestSec,
    String? lastSwapFromId,
    String? lastSwapToId,
    bool clearSwap = false,
  }) {
    return WorkoutSessionUi(
      session: clearSession ? null : (session ?? this.session),
      rest: clearRest ? null : (rest ?? this.rest),
      setRestSec: setRestSec ?? this.setRestSec,
      exerciseRestSec: exerciseRestSec ?? this.exerciseRestSec,
      lastSwapFromId:
          clearSwap ? null : (lastSwapFromId ?? this.lastSwapFromId),
      lastSwapToId: clearSwap ? null : (lastSwapToId ?? this.lastSwapToId),
    );
  }
}

final workoutSessionProvider =
    NotifierProvider<WorkoutSessionController, WorkoutSessionUi>(
  WorkoutSessionController.new,
);

class WorkoutSessionController extends Notifier<WorkoutSessionUi> {
  Timer? _persistDebounce;
  ActiveSession? _pendingPersist;
  Future<ActiveSession>? _startInFlight;
  var lastSkipOfferSwap = false;

  @override
  WorkoutSessionUi build() {
    ref.onDispose(() {
      _persistDebounce?.cancel();
    });
    return const WorkoutSessionUi();
  }

  WorkoutSessionStore get _store => ref.read(workoutSessionStoreProvider);

  Future<void> _applyRestPrefs() async {
    final prefs = ref.read(final9PrefsProvider).prefs;
    state = state.copyWith(
      setRestSec: clampSetRestSeconds(prefs.setRestSeconds),
      exerciseRestSec: clampExerciseRestSeconds(prefs.exerciseRestSeconds),
    );
  }

  Future<void> bootstrap() async {
    await _applyRestPrefs();
    final existing = await _store.load();
    final today = _today();
    if (existing != null && existing.date != today) {
      await _store.clear();
      try {
        final ui = ref.read(pocketUiProvider);
        await ref.read(pocketUiProvider.notifier).patch(
              ui.copyWith(unfinishedRecent: ui.unfinishedRecent + 1),
            );
      } catch (_) {}
    }
    final local = existing != null && existing.date == today ? existing : null;
    if (await _isLiveApiSession()) {
      try {
        final raw =
            await ref.read(pocketMemberRepositoryProvider).fetchTodaySession();
        final nest = _sessionFromNestPayload(raw);
        if (nest != null) {
          _restoreCurrentIndex(nest, local);
          await _persist(nest);
          state = state.copyWith(session: nest);
          return;
        }
        final sessionRaw = raw['session'];
        final status = sessionRaw is Map
            ? '${sessionRaw['status'] ?? ''}'.toLowerCase()
            : '';
        if (status == 'completed' || status == 'closed') {
          await _store.clear();
          state = state.copyWith(clearSession: true, clearRest: true);
          return;
        }
      } on ApiFailure {
        rethrow;
      } catch (_) {}
    }
    if (local == null) return;
    state = state.copyWith(session: local);
  }

  void _restoreCurrentIndex(ActiveSession nest, ActiveSession? local) {
    if (local != null &&
        local.remoteSessionId != null &&
        local.remoteSessionId == nest.remoteSessionId &&
        local.currentIndex >= 0 &&
        local.currentIndex < nest.exerciseIds.length) {
      final id = nest.exerciseIds[local.currentIndex];
      if (nest.outcomes[id] == ExerciseOutcome.pending) {
        nest.currentIndex = local.currentIndex;
        return;
      }
    }
    final pending = nest.exerciseIds.indexWhere(
      (id) => nest.outcomes[id] == ExerciseOutcome.pending,
    );
    if (pending >= 0) nest.currentIndex = pending;
  }

  Future<ActiveSession> startWorkout(
    List<Map<String, dynamic>> exercises, {
    int startIndex = 0,
  }) {
    final inFlight = _startInFlight;
    if (inFlight != null) return inFlight;
    final future = _startWorkoutInner(exercises, startIndex: startIndex);
    _startInFlight = future;
    return future.whenComplete(() {
      if (identical(_startInFlight, future)) _startInFlight = null;
    });
  }

  Future<ActiveSession> _startWorkoutInner(
    List<Map<String, dynamic>> exercises, {
    int startIndex = 0,
  }) async {
    final prefs = ref.read(final9PrefsProvider).prefs;
    final visible = filterExercisesByBlockPrefs(exercises, prefs);
    if (visible.isEmpty) {
      throw StateError('No exercises to start');
    }
    await _applyRestPrefs();
    final existing = state.session ?? await _store.load();
    if (existing != null &&
        existing.date == _today() &&
        existing.exerciseIds.isNotEmpty) {
      if (await _isLiveApiSession()) {
        try {
          final today =
              await ref.read(pocketMemberRepositoryProvider).fetchTodaySession();
          final nest = _sessionFromNestPayload(
            today,
            localExercises: visible,
          );
          if (nest != null) {
            _restoreCurrentIndex(nest, existing);
            await _persist(nest);
            state = state.copyWith(session: nest, clearRest: true);
            return nest;
          }
        } on ApiFailure {
          rethrow;
        } catch (_) {}
      }
      state = state.copyWith(session: existing, clearRest: true);
      return existing;
    }

    // Live JWT + API → Nest POST /sessions/start (demo stays local).
    if (await _isLiveApiSession()) {
      final nest = await _tryStartNestSession(
        startIndex: startIndex,
        localExercises: visible,
      );
      if (nest == null) {
        throw ApiFailure(
          'Could not start workout on server. Generate a plan first, then retry.',
          endpoint: ApiEndpoints.sessionsStart,
        );
      }
      await _persist(nest);
      state = state.copyWith(session: nest, clearRest: true, clearSwap: true);
      return nest;
    }

    final session = _buildLocalSession(visible, startIndex: startIndex);
    await _persist(session);
    state = state.copyWith(session: session, clearRest: true, clearSwap: true);
    return session;
  }

  /// Rule 10: Nest `/sessions/return/start` (return protocol or continue_plan).
  Future<ActiveSession?> startReturnWorkout({
    bool continuePlan = false,
    bool startLower = false,
  }) async {
    await _applyRestPrefs();
    if (!await _isLiveApiSession()) return null;
    try {
      final raw = await ref
          .read(pocketMemberRepositoryProvider)
          .startReturnNestSession(
            continuePlan: continuePlan,
            startLower: startLower,
          );
      final nest = _sessionFromNestPayload(raw);
      if (nest == null) return null;
      await _persist(nest);
      state = state.copyWith(session: nest, clearRest: true, clearSwap: true);
      return nest;
    } on ApiFailure {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  ActiveSession _buildLocalSession(
    List<Map<String, dynamic>> exercises, {
    int startIndex = 0,
    String? remoteSessionId,
  }) {
    final ids = <String>[];
    final byId = <String, Map<String, dynamic>>{};
    final outcomes = <String, ExerciseOutcome>{};
    final byExercise = <String, ExerciseSessionState>{};

    for (var i = 0; i < exercises.length; i++) {
      final ex = Map<String, dynamic>.from(exercises[i]);
      final id = exerciseStableId(ex, i);
      ids.add(id);
      byId[id] = ex;
      outcomes[id] = parseExerciseOutcome(ex['outcome']);
      final setCount = _positiveInt(
        ex['sets'] ?? ex['plan_sets'] ?? ex['logged_sets'],
        fallback: 3,
      );
      final reps =
          '${ex['reps'] ?? ex['repetitions'] ?? ex['plan_reps_max'] ?? ''}';
      final weight = starterWeightKg(ex);
      final exerciseState = ExerciseSessionState(
        sets: [
          for (var s = 0; s < setCount; s++)
            SetLog(
              reps: reps,
              weightKg: weight,
              status: SetStatus.pending,
            ),
        ],
        targetReps: reps,
        originalSetCount: setCount,
      );
      applySetLogs(exerciseState, ex['set_logs']);
      if (outcomes[id] == ExerciseOutcome.completed) {
        for (final set in exerciseState.sets) {
          set.status = SetStatus.done;
        }
      }
      byExercise[id] = exerciseState;
    }

    return ActiveSession(
      date: _today(),
      exerciseIds: ids,
      exercisesById: byId,
      outcomes: outcomes,
      byExerciseId: byExercise,
      currentIndex: startIndex.clamp(0, ids.isEmpty ? 0 : ids.length - 1),
      remoteSessionId: remoteSessionId,
    );
  }

  Future<bool> _isLiveApiSession() async {
    if (ApiConfig.baseUrl.isEmpty) return false;
    final token =
        await ref.read(pocketMemberRepositoryProvider).api.tokenStore.readToken();
    return token != null &&
        token.isNotEmpty &&
        !MockAuth.isMockToken(token);
  }

  Future<ActiveSession?> _tryStartNestSession({
    int startIndex = 0,
    List<Map<String, dynamic>> localExercises = const [],
  }) async {
    if (!await _isLiveApiSession()) return null;
    final repo = ref.read(pocketMemberRepositoryProvider);
    try {
      final raw = await repo.startNestSession();
      return _sessionFromNestPayload(
        raw,
        startIndex: startIndex,
        localExercises: localExercises,
      );
    } on ApiFailure catch (e) {
      // 409 conflict → resume in-progress via /sessions/today
      if (e.statusCode == 409) {
        try {
          final today = await repo.fetchTodaySession();
          return _sessionFromNestPayload(
            today,
            startIndex: startIndex,
            localExercises: localExercises,
          );
        } catch (_) {
          return null;
        }
      }
      rethrow;
    }
  }

  ActiveSession? _sessionFromNestPayload(
    Map<String, dynamic> raw, {
    int startIndex = 0,
    List<Map<String, dynamic>> localExercises = const [],
  }) {
    final sessionRaw = raw['session'];
    if (sessionRaw is! Map) return null;
    final sessionMap = Map<String, dynamic>.from(sessionRaw);
    final remoteId = '${sessionMap['id'] ?? ''}'.trim();
    if (remoteId.isEmpty) return null;
    final status = '${sessionMap['status'] ?? 'in_progress'}'.toLowerCase();
    if (status != 'in_progress') return null;

    final exercisesRaw = raw['exercises'];
    final list = <Map<String, dynamic>>[];
    if (exercisesRaw is List) {
      for (final row in exercisesRaw.whereType<Map>()) {
        final map = Map<String, dynamic>.from(row);
        final catalog = map['catalog'];
        if (catalog is Map) {
          map['name'] = catalog['name'] ?? map['name'];
        }
        map['session_exercise_id'] = map['id'];
        map['sets'] = map['plan_sets'] ?? map['sets'] ?? 3;
        map['reps'] = map['plan_reps_max'] ?? map['reps'];
        // Prefer Nest plan_block for Floor / Cardio / Pro labeling.
        if (map['block'] == null && map['plan_block'] != null) {
          map['block'] = map['plan_block'];
          map['category'] = map['plan_block'];
        }
        _mergeLocalExerciseMedia(map, localExercises);
        list.add(map);
      }
    }
    if (list.isEmpty) return null;
    final prefs = ref.read(final9PrefsProvider).prefs;
    final visible = filterExercisesByBlockPrefs(list, prefs);
    if (visible.isEmpty) return null;
    return _buildLocalSession(
      visible,
      startIndex: startIndex,
      remoteSessionId: remoteId,
    );
  }

  void _mergeLocalExerciseMedia(
    Map<String, dynamic> map,
    List<Map<String, dynamic>> localExercises,
  ) {
    if (localExercises.isEmpty) return;
    final id = '${map['exercise_id'] ?? ''}'.trim();
    final name = '${map['name'] ?? map['exercise_name'] ?? ''}'.trim().toLowerCase();
    Map<String, dynamic>? local;
    for (final row in localExercises) {
      final rowId = '${row['exercise_id'] ?? row['id'] ?? ''}'.trim();
      if (id.isNotEmpty && rowId == id) {
        local = row;
        break;
      }
      final rowName =
          '${row['name'] ?? row['exercise_name'] ?? ''}'.trim().toLowerCase();
      if (name.isNotEmpty && rowName == name) {
        local = row;
        break;
      }
    }
    if (local == null) return;
    for (final key in const [
      'name',
      'image_url',
      'video_url',
      'figure_url',
      'muscle',
      'muscles',
    ]) {
      final current = '${map[key] ?? ''}'.trim();
      final next = local[key];
      if (current.isEmpty && next != null && '$next'.trim().isNotEmpty) {
        map[key] = next;
      }
    }
  }

  Future<void> _softNest(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {}
  }

  Future<RestKind?> completeSet(int setIndex) async {
    final session = state.session;
    if (session == null) return null;
    final id = session.currentId;
    if (id == null) return null;
    final exState = session.byExerciseId[id];
    if (exState == null) return null;
    if (setIndex < 0 || setIndex >= exState.sets.length) return null;
    if (exState.sets[setIndex].status == SetStatus.done) return null;

    exState.sets[setIndex].status = SetStatus.done;
    final allDone = exState.sets.every((s) => s.status == SetStatus.done);

    RestKind? kind;
    if (allDone) {
      session.outcomes[id] = ExerciseOutcome.completed;
      final after = restAfterSecondsForExercise(
        session.exercisesById[id],
        userRestSec: state.exerciseRestSec,
      );
      if (after > 0) {
        kind = RestKind.exerciseRest;
        _startRest(kind, after);
      }
    } else {
      kind = RestKind.setRest;
      final exercise = session.exercisesById[id];
      final sec = restSecondsForExercise(
        exercise,
        userRestSec: state.setRestSec,
      );
      _startRest(kind, sec);
    }

    await _persist(session);
    state = state.copyWith(session: session);
    unawaited(_syncNestLog(session, id, outcome: allDone ? 'done' : null));
    return kind;
  }

  Future<void> _syncNestLog(
    ActiveSession session,
    String exerciseId, {
    String? outcome,
  }) async {
    final remote = session.remoteSessionId;
    final sexId = session.sessionExerciseIdFor(exerciseId);
    if (remote == null || sexId == null) return;
    final exState = session.byExerciseId[exerciseId];
    if (exState == null) return;
    final sets = <Map<String, dynamic>>[];
    final exercise = session.exercisesById[exerciseId];
    final holdList = exercise?['hold_set_seconds'];
    for (var i = 0; i < exState.sets.length; i++) {
      final s = exState.sets[i];
      if (s.status != SetStatus.done) continue;
      int? holdSec;
      if (holdList is List && holdList.isNotEmpty) {
        final raw = holdList[i < holdList.length ? i : holdList.length - 1];
        holdSec = raw is num ? raw.round() : int.tryParse('$raw');
      }
      sets.add({
        'set_no': i + 1,
        'reps': int.tryParse(s.reps) ?? 0,
        if (s.weightKg != null) 'weight_kg': s.weightKg,
        if (holdSec != null && holdSec > 0) 'hold_seconds': holdSec,
      });
    }
    if (sets.isEmpty) return;
    await _softNest(() async {
      await ref.read(pocketMemberRepositoryProvider).logNestSets(
            remote,
            sexId,
            sets: sets,
            outcome: outcome,
          );
    });
  }

  void skipRest() {
    final rest = state.rest;
    if (rest == null) return;
    final kind = rest.kind;
    state = state.copyWith(clearRest: true);
    if (kind == RestKind.exerciseRest) {
      _advanceAfterExerciseRest();
    }
  }

  void onRestExpired() {
    final rest = state.rest;
    if (rest == null) return;
    final kind = rest.kind;
    state = state.copyWith(clearRest: true);
    if (kind == RestKind.exerciseRest) {
      _advanceAfterExerciseRest();
    }
  }

  void adjustRest(int deltaSec) {
    final rest = state.rest;
    if (rest == null) return;
    final nextTotal = rest.kind == RestKind.setRest
        ? clampSetRestSeconds(rest.totalSec + deltaSec)
        : clampExerciseRestSeconds(rest.totalSec + deltaSec);
    final remaining = rest.remainingSec();
    final delta = nextTotal - rest.totalSec;
    rest.totalSec = nextTotal;
    final nextLeft = remaining + delta;
    if (rest.paused) {
      rest.pausedLeft = nextLeft < 0 ? 0 : nextLeft;
    } else {
      rest.endsAt = DateTime.now().add(Duration(seconds: nextLeft));
    }
    state = state.copyWith(rest: rest);
  }

  void pauseRest() {
    final rest = state.rest;
    if (rest == null || rest.paused) return;
    rest.pausedLeft = rest.remainingSec();
    state = state.copyWith(rest: rest);
  }

  void resumeRest() {
    final rest = state.rest;
    if (rest == null || rest.pausedLeft == null) return;
    rest.endsAt = DateTime.now().add(Duration(seconds: rest.pausedLeft!));
    rest.pausedLeft = null;
    state = state.copyWith(rest: rest);
  }

  void focusExercise(int index) {
    final session = state.session;
    if (session == null || state.isResting) return;
    if (index < 0 || index >= session.exerciseIds.length) return;
    session.currentIndex = index;
    _persist(session);
    state = state.copyWith(session: session, clearRest: true);
  }

  int setChangeCount() {
    final session = state.session;
    if (session == null) return 0;
    var changed = 0;
    for (final id in session.exerciseIds) {
      final ex = session.exercisesById[id];
      if (!_isAdjustableSets(ex)) continue;
      final st = session.byExerciseId[id];
      if (st != null && st.sets.length != st.originalSetCount) changed++;
    }
    return changed;
  }

  int strengthCount() {
    final session = state.session;
    if (session == null) return 0;
    return session.exerciseIds.where((id) {
      return _isAdjustableSets(session.exercisesById[id]);
    }).length;
  }

  int setAdjustCap() {
    final n = strengthCount();
    if (n <= 0) return 1;
    final half = (n / 2).floor();
    return half < 1 ? 1 : half;
  }

  Future<String?> addSet() async {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return 'No exercise is open.';
    final ex = session.exercisesById[id];
    if (_isLockedSetBlock(ex)) {
      return 'Pro Workout and Floor Work sets cannot be changed.';
    }
    final st = session.byExerciseId[id];
    if (st == null) return 'No exercise is open.';
    final alreadyChanged = st.sets.length != st.originalSetCount;
    if (!alreadyChanged && setChangeCount() >= setAdjustCap()) {
      return 'Set-adjust limit reached for today (${setAdjustCap()})';
    }
    st.sets.add(SetLog(reps: st.targetReps));
    await _persist(session);
    state = state.copyWith(session: session);
    return null;
  }

  Future<String?> removeSet() async {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return 'No exercise is open.';
    final ex = session.exercisesById[id];
    if (_isLockedSetBlock(ex)) {
      return 'Pro Workout and Floor Work sets cannot be changed.';
    }
    final st = session.byExerciseId[id];
    if (st == null) return 'No exercise is open.';
    if (st.sets.length <= 1) return 'At least 1 set.';
    if (st.sets.last.status == SetStatus.done) {
      return 'Undo the last logged set before removing it.';
    }
    final alreadyChanged = st.sets.length != st.originalSetCount;
    if (!alreadyChanged && setChangeCount() >= setAdjustCap()) {
      return 'Set-adjust limit reached for today (${setAdjustCap()})';
    }
    st.sets.removeLast();
    await _persist(session);
    state = state.copyWith(session: session);
    return null;
  }

  static bool _isCardioOrPro(Map<String, dynamic>? ex) {
    if (ex == null) return false;
    final cat = '${ex['category'] ?? ex['block'] ?? ex['plan_block'] ?? ''}'
        .toLowerCase();
    final title = '${ex['name'] ?? ex['title'] ?? ''}'.toLowerCase();
    return cat.contains('cardio') ||
        cat.contains('mobility') ||
        cat.contains('pro') ||
        title.contains('treadmill') ||
        title.contains('stretch');
  }

  static bool _isFloorBlock(Map<String, dynamic>? ex) {
    if (ex == null) return false;
    final cat = '${ex['category'] ?? ex['block'] ?? ex['plan_block'] ?? ''}'
        .toLowerCase();
    if (cat.contains('floor')) return true;
    final title = '${ex['name'] ?? ex['title'] ?? ''}'.toLowerCase();
    return title.contains('skater') ||
        title.contains('mountain climber') ||
        title.contains('jumping jack');
  }

  static bool _isLockedSetBlock(Map<String, dynamic>? ex) =>
      _isCardioOrPro(ex) || _isFloorBlock(ex);

  static bool _isAdjustableSets(Map<String, dynamic>? ex) =>
      !_isLockedSetBlock(ex);

  Future<bool> completeCurrentExercise() async {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return false;
    final st = session.byExerciseId[id];
    if (st == null) return false;
    for (final set in st.sets) {
      set.status = SetStatus.done;
    }
    session.outcomes[id] = ExerciseOutcome.completed;
    final after = restAfterSecondsForExercise(
      session.exercisesById[id],
      userRestSec: state.exerciseRestSec,
    );
    await _persist(session);
    if (after > 0) {
      _startRest(RestKind.exerciseRest, after);
      state = state.copyWith(session: session);
    } else {
      state = state.copyWith(session: session, clearRest: true);
    }
    await _syncNestLog(session, id, outcome: 'done');
    return session.outcomes.values.every((o) => o != ExerciseOutcome.pending);
  }

  int restAfterForCurrent() {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return 0;
    return restAfterSecondsForExercise(
      session.exercisesById[id],
      userRestSec: state.exerciseRestSec,
    );
  }

  /// Skip current exercise. Pass [confirmHalf] after Rule 15 half-skip confirm.
  /// Throws [ApiFailure] with code `HALF_SKIP_WARNING` when Nest requires confirm.
  Future<bool> skipCurrent({bool confirmHalf = false}) async {
    final session = state.session;
    if (session == null || state.isResting) return false;
    final id = session.currentId;
    if (id == null) return false;
    final remote = session.remoteSessionId;
    final sexId = await ensureSessionExerciseId(id);
    Map<String, dynamic> skipRes = const {};
    if (remote != null && remote.isNotEmpty) {
      if (sexId == null) {
        throw ApiFailure(
          'Could not find this exercise in today\'s session. Try again.',
        );
      }
      skipRes = await ref.read(pocketMemberRepositoryProvider).skipNestExercise(
            remote,
            sexId,
            confirmHalf: confirmHalf,
          );
    }
    lastSkipOfferSwap = skipRes['offer_swap'] == true;
    final live = state.session ?? session;
    final skipId = live.currentId ?? id;
    live.outcomes[skipId] = ExerciseOutcome.skipped;
    if (live.outcomes.containsKey(id)) {
      live.outcomes[id] = ExerciseOutcome.skipped;
    }
    await _persist(live);
    state = state.copyWith(session: live, clearRest: true);
    focusNextPending();
    final after = state.session ?? live;
    return after.outcomes.values.every((o) => o != ExerciseOutcome.pending);
  }

  /// Rule 15: redo a skipped exercise while the session is still open.
  Future<String?> redoSkipped(String exerciseId) async {
    final session = state.session;
    if (session == null) return 'No active session';
    if (session.outcomes[exerciseId] != ExerciseOutcome.skipped) {
      return 'Only a skipped exercise can be redone';
    }
    final remote = session.remoteSessionId;
    final sexId = await ensureSessionExerciseId(exerciseId);
    if (remote != null && sexId != null) {
      try {
        await ref
            .read(pocketMemberRepositoryProvider)
            .redoNestExercise(remote, sexId);
        final today = await ref
            .read(pocketMemberRepositoryProvider)
            .fetchTodaySession();
        final nest = _sessionFromNestPayload(today);
        if (nest != null) {
          final idx = nest.exerciseIds.indexOf(exerciseId);
          if (idx >= 0) nest.currentIndex = idx;
          await _persist(nest);
          state = state.copyWith(session: nest, clearRest: true);
        }
        return null;
      } on ApiFailure catch (e) {
        return e.message;
      }
    }
    session.outcomes[exerciseId] = ExerciseOutcome.pending;
    final idx = session.exerciseIds.indexOf(exerciseId);
    if (idx >= 0) session.currentIndex = idx;
    await _persist(session);
    state = state.copyWith(session: session, clearRest: true);
    return null;
  }

  /// Rule 15: swap a just-skipped exercise with "I don't like it".
  Future<List<Map<String, dynamic>>> swapOptionsFor(String exerciseId) async {
    final session = state.session;
    if (session == null) return const [];
    final remote = session.remoteSessionId;
    final sexId = await ensureSessionExerciseId(exerciseId);
    if (remote == null || sexId == null) return const [];
    final payload = await ref
        .read(pocketMemberRepositoryProvider)
        .fetchSwapOptions(remote, sexId);
    final nested = payload['data'];
    final items = payload['items'] ??
        (nested is Map ? nested['items'] : null);
    if (items is! List) return const [];
    return [
      for (final row in items)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  Future<String?> swapSkipped(
    String exerciseId, {
    String reason = 'dont_like',
    String? replacementId,
  }) async {
    final session = state.session;
    if (session == null) return 'No active session';
    final remote = session.remoteSessionId;
    final sexId = await ensureSessionExerciseId(exerciseId);
    if (remote == null || sexId == null) return 'Swap needs a live session';
    try {
      await ref.read(pocketMemberRepositoryProvider).swapNestExercise(
            remote,
            sexId,
            reason: reason,
            exerciseId: replacementId,
          );
      return null;
    } on ApiFailure catch (e) {
      return e.message;
    }
  }

  /// Returns null on success, or Nest/local error message (swap-cap / floor-lock).
  Future<String?> swapCurrent(
    String candidateId, {
    String reason = 'dont_like',
    String? replacementId,
  }) async {
    final session = state.session;
    if (session == null || state.isResting) return 'No active session';
    final currentId = session.currentId;
    if (currentId == null) return 'No current exercise';
    final exState = session.byExerciseId[currentId];
    if (exState == null || exState.doneCount > 0) {
      return 'Cannot swap after sets are logged';
    }
    if (session.outcomes[currentId] != ExerciseOutcome.pending) {
      return 'Can only swap a pending exercise';
    }
    final currentEx = session.exercisesById[currentId];
    final block =
        '${currentEx?['block'] ?? currentEx?['category'] ?? ''}'.toLowerCase();
    if (block == 'floor') {
      return 'Floor Work cannot be swapped.';
    }
    final remote = session.remoteSessionId;
    final sexId = await ensureSessionExerciseId(currentId);
    final live = state.session ?? session;
    final liveId = live.currentId ?? currentId;
    if (remote != null && remote.isNotEmpty && sexId == null) {
      return 'Could not find this exercise in today\'s session. Try again.';
    }
    if (remote != null && sexId != null) {
      try {
        await ref.read(pocketMemberRepositoryProvider).swapNestExercise(
              remote,
              sexId,
              reason: reason,
              exerciseId: replacementId ??
                  (candidateId != liveId ? candidateId : null),
            );
        final today = await ref
            .read(pocketMemberRepositoryProvider)
            .fetchTodaySession();
        final nest = _sessionFromNestPayload(
          today,
          startIndex: live.currentIndex,
        );
        if (nest != null) {
          nest.currentIndex = live.currentIndex.clamp(
            0,
            nest.exerciseIds.isEmpty ? 0 : nest.exerciseIds.length - 1,
          );
          await _persist(nest);
          state = state.copyWith(session: nest, clearRest: true);
        }
        return null;
      } on ApiFailure catch (e) {
        return e.message;
      }
    }
    if (!session.exerciseIds.contains(candidateId)) {
      return 'Swap candidate not in today\'s plan';
    }
    if (candidateId == currentId) return 'Pick a different exercise';

    final idx = session.currentIndex;
    final fromId = currentId;
    session.exerciseIds[idx] = candidateId;
    session.byExerciseId.putIfAbsent(
      candidateId,
      () {
        final ex = session.exercisesById[candidateId]!;
        final setCount = _positiveInt(ex['sets'], fallback: 3);
        final reps = '${ex['reps'] ?? ex['repetitions'] ?? ''}';
        return ExerciseSessionState(
          sets: List.generate(setCount, (_) => SetLog(reps: reps)),
          targetReps: reps,
        );
      },
    );
    await _persist(session);
    state = state.copyWith(
      session: session,
      lastSwapFromId: fromId,
      lastSwapToId: candidateId,
      clearRest: true,
    );
    return null;
  }

  Future<void> persistPaused() async {
    final session = state.session;
    if (session == null) return;
    await _persist(session);
  }

  Future<void> pauseRemoteSession() async {
    final remote = state.session?.remoteSessionId;
    if (remote == null || remote.isEmpty) return;
    await ref.read(pocketMemberRepositoryProvider).pauseNestSession(remote);
  }

  Future<void> undoSwap() async {
    final from = state.lastSwapFromId;
    final to = state.lastSwapToId;
    final session = state.session;
    if (from == null || to == null || session == null) return;
    final idx = session.exerciseIds.indexOf(to);
    if (idx < 0) return;
    final exState = session.byExerciseId[to];
    if (exState != null && exState.doneCount > 0) return;
    session.exerciseIds[idx] = from;
    session.currentIndex = idx;
    await _persist(session);
    state = state.copyWith(session: session, clearSwap: true, clearRest: true);
  }

  /// Completes Nest session when live. Returns Nest summary flags (or `{ok, synced}`).
  Future<Map<String, dynamic>> finishWorkout({bool discarded = false}) async {
    var synced = true;
    final flags = <String, dynamic>{'ok': true, 'synced': true};
    final session = state.session;
    if (session != null && !discarded) {
      final remote = session.remoteSessionId;
      if (remote != null && remote.isNotEmpty) {
        try {
          final complete = await ref
              .read(pocketMemberRepositoryProvider)
              .completeNestSession(remote);
          final summary = complete['summary'];
          if (summary is Map) {
            flags.addAll(Map<String, dynamic>.from(summary));
          } else {
            flags.addAll(complete);
          }
        } catch (_) {
          synced = false;
        }
      }
      final completed = session.outcomes.values
          .where((o) => o == ExerciseOutcome.completed)
          .length;
      try {
        await ref.read(pocketMemberRepositoryProvider).postWorkoutProgress({
          'date': session.date,
          'completed_exercises': completed,
          'total_exercises': session.exerciseIds.length,
          'exercise_ids': session.exerciseIds,
          'source': 'flutter_pocket',
        });
      } catch (_) {
        synced = false;
      }
    }
    await _store.clear();
    state = WorkoutSessionUi(
      setRestSec: state.setRestSec,
      exerciseRestSec: state.exerciseRestSec,
    );
    flags['synced'] = discarded ? true : synced;
    flags['ok'] = discarded ? true : synced;
    return flags;
  }

  void updateSetReps(int setIndex, String reps) {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return;
    final sets = session.byExerciseId[id]?.sets;
    if (sets == null || setIndex < 0 || setIndex >= sets.length) return;
    sets[setIndex].reps = reps;
    copyRemainingUnfinishedSets(sets, setIndex, reps: reps);
    state = state.copyWith(session: session);
    _persistDebounced(session);
  }

  void updateSetWeight(int setIndex, double? weightKg) {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return;
    final sets = session.byExerciseId[id]?.sets;
    if (sets == null || setIndex < 0 || setIndex >= sets.length) return;
    sets[setIndex].weightKg = weightKg;
    copyRemainingUnfinishedSets(
      sets,
      setIndex,
      weightKg: weightKg,
      copyWeight: true,
    );
    state = state.copyWith(session: session);
    _persistDebounced(session);
  }

  Future<void> customizeCurrent({
    required int setCount,
    required String targetReps,
    double? defaultWeightKg,
  }) async {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null || state.isResting) return;
    final existing = session.byExerciseId[id];
    if (existing == null) return;
    final count = setCount.clamp(1, 12);
    final nextSets = <SetLog>[];
    for (var i = 0; i < count; i++) {
      if (i < existing.sets.length) {
        final copy = existing.sets[i].copy();
        if (copy.status != SetStatus.done) {
          copy.reps = targetReps;
          copy.weightKg = defaultWeightKg ?? copy.weightKg;
        }
        nextSets.add(copy);
      } else {
        nextSets.add(
          SetLog(reps: targetReps, weightKg: defaultWeightKg),
        );
      }
    }
    session.byExerciseId[id] = ExerciseSessionState(
      sets: nextSets,
      targetReps: targetReps,
    );
    await _persist(session);
    state = state.copyWith(session: session);
  }

  Future<void> applyWeightToCurrent(double weightKg) async {
    final session = state.session;
    final id = session?.currentId;
    if (session == null || id == null) return;
    final exState = session.byExerciseId[id];
    if (exState == null) return;
    for (final set in exState.sets) {
      set.weightKg ??= weightKg;
    }
    await _persist(session);
    state = state.copyWith(session: session);
  }

  void setRestDefaults({int? setRestSec, int? exerciseRestSec}) {
    state = state.copyWith(
      setRestSec:
          setRestSec == null ? null : clampSetRestSeconds(setRestSec),
      exerciseRestSec: exerciseRestSec == null
          ? null
          : clampExerciseRestSeconds(exerciseRestSec),
    );
  }

  List<Map<String, dynamic>> swapCandidates() {
    final session = state.session;
    final currentId = session?.currentId;
    if (session == null || currentId == null) return const [];
    final current = session.exercisesById[currentId];
    final lane = _lane(current);
    final out = <Map<String, dynamic>>[];
    for (final id in session.exerciseIds) {
      if (id == currentId) continue;
      final ex = session.exercisesById[id];
      if (ex == null) continue;
      if (lane != null && _lane(ex) != null && _lane(ex) != lane) continue;
      out.add({...ex, '_sessionId': id});
    }
    // If filter emptied list, fall back to any other in today's plan.
    if (out.isEmpty) {
      for (final id in session.exerciseIds) {
        if (id == currentId) continue;
        final ex = session.exercisesById[id];
        if (ex != null) out.add({...ex, '_sessionId': id});
      }
    }
    return out;
  }

  void _startRest(RestKind kind, int totalSec) {
    state = state.copyWith(
      rest: RestUi(
        kind: kind,
        endsAt: DateTime.now().add(Duration(seconds: totalSec)),
        totalSec: totalSec,
      ),
    );
  }

  void _advanceAfterExerciseRest() {
    focusNextPending();
  }

  void focusNextPending() {
    final session = state.session;
    if (session == null) return;
    final next = nextPendingExerciseIndex(session);
    if (next == null) return;
    session.currentIndex = next;
    _persist(session);
    state = state.copyWith(session: session, clearRest: true);
  }

  Future<String?> ensureSessionExerciseId(String exerciseId) async {
    final session = state.session;
    if (session == null) return null;
    final existing = session.sessionExerciseIdFor(exerciseId);
    if (existing != null) return existing;
    final remote = session.remoteSessionId;
    if (remote == null || remote.isEmpty) return null;
    try {
      final today =
          await ref.read(pocketMemberRepositoryProvider).fetchTodaySession();
      final nest = _sessionFromNestPayload(today, startIndex: session.currentIndex);
      if (nest == null) return null;
      _restoreCurrentIndex(nest, session);
      await _persist(nest);
      state = state.copyWith(session: nest);
      final mapped = nest.sessionExerciseIdFor(exerciseId) ??
          nest.sessionExerciseIdFor(nest.currentId ?? '');
      if (mapped != null) return mapped;
      final current = session.exercisesById[exerciseId];
      final catalog = '${current?['exercise_id'] ?? current?['id'] ?? ''}'.trim();
      final name = current == null
          ? ''
          : '${current['name'] ?? current['title'] ?? ''}'.trim().toLowerCase();
      for (final id in nest.exerciseIds) {
        final row = nest.exercisesById[id];
        if (row == null) continue;
        final rowCatalog = '${row['exercise_id'] ?? ''}'.trim();
        final rowName =
            '${row['name'] ?? row['title'] ?? ''}'.trim().toLowerCase();
        if (catalog.isNotEmpty && catalog == rowCatalog) {
          return nest.sessionExerciseIdFor(id);
        }
        if (name.isNotEmpty && name == rowName) {
          return nest.sessionExerciseIdFor(id);
        }
      }
    } on ApiFailure {
      rethrow;
    } catch (_) {}
    return null;
  }

  void _persistDebounced(ActiveSession session) {
    _pendingPersist = session;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 400), () async {
      final pending = _pendingPersist;
      if (pending == null) return;
      _pendingPersist = null;
      await _store.save(pending);
    });
  }

  Future<void> _persist(ActiveSession session) async {
    _persistDebounce?.cancel();
    _pendingPersist = null;
    await _store.save(session);
  }

  static String _today() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-'
        '${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  static int _positiveInt(dynamic value, {required int fallback}) {
    final parsed = value is int ? value : int.tryParse('$value');
    return parsed == null || parsed < 1 ? fallback : parsed;
  }

  static String? _lane(Map<String, dynamic>? ex) {
    if (ex == null) return null;
    final raw =
        ex['category'] ?? ex['body_part'] ?? ex['muscle'] ?? ex['group'];
    final s = '${raw ?? ''}'.trim().toLowerCase();
    return s.isEmpty ? null : s;
  }
}

/// Hide Cardio / Pro rows when Plan Setup toggles are off (rows may still exist on Nest plan).
List<Map<String, dynamic>> filterExercisesByBlockPrefs(
  List<Map<String, dynamic>> exercises,
  Final9Prefs prefs,
) {
  return exercises.where((raw) {
    final cat = '${raw['category'] ?? raw['block'] ?? raw['plan_block'] ?? ''}'
        .toLowerCase();
    final title = '${raw['name'] ?? raw['title'] ?? ''}'.toLowerCase();
    final isCardio = cat.contains('cardio') ||
        title.contains('treadmill') ||
        title.contains('elliptical');
    final isPro = cat.contains('pro') ||
        cat.contains('mobility') ||
        title.contains('stretch');
    if (!prefs.cardioEnabled && isCardio) return false;
    if (!prefs.proWorkoutEnabled && isPro) return false;
    return true;
  }).toList();
}
