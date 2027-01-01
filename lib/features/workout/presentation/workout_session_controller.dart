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
import '../domain/customise_flags.dart';
import '../domain/exercise_kind.dart';
import '../domain/exercise_timer.dart';

class WorkoutSessionUi {
  const WorkoutSessionUi({
    this.session,
    this.rest,
    this.setRestSec = setRestSecondsDefault,
    this.exerciseRestSec = exerciseRestSecondsDefault,
  });

  final ActiveSession? session;
  final RestUi? rest;
  final int setRestSec;
  final int exerciseRestSec;

  bool get isResting => rest != null && rest!.remainingSec() > 0;

  WorkoutSessionUi copyWith({
    ActiveSession? session,
    bool clearSession = false,
    RestUi? rest,
    bool clearRest = false,
    int? setRestSec,
    int? exerciseRestSec,
  }) {
    return WorkoutSessionUi(
      session: clearSession ? null : (session ?? this.session),
      rest: clearRest ? null : (rest ?? this.rest),
      setRestSec: setRestSec ?? this.setRestSec,
      exerciseRestSec: exerciseRestSec ?? this.exerciseRestSec,
    );
  }
}

const swapSkipClosedMessage = 'Swap and Skip close once a set is done';
const sessionRowMissingMessage =
    'Could not find this exercise in today\'s session. Try again.';
const swapEmptyMessage =
    'No allowed replacement is available for this exercise at your level.';
const swapReloadFailedMessage =
    'The exercise was swapped, but today\'s workout did not reload. Check your connection and try again.';

/// Nest `GET swap-options`. An empty list carries the Nest message.
class SwapOptionsResult {
  const SwapOptionsResult({
    required this.items,
    required this.message,
    this.algorithmPickId,
    this.relaxedPlanFilter = false,
  });

  factory SwapOptionsResult.fromPayload(Map<String, dynamic> payload) {
    final nested = payload['data'];
    final body = payload['items'] == null && nested is Map
        ? Map<String, dynamic>.from(nested)
        : payload;
    final items = body['items'];
    final message = '${body['message'] ?? ''}'.trim();
    final pick = '${body['algorithm_pick_id'] ?? ''}'.trim();
    return SwapOptionsResult(
      items: [
        if (items is List)
          for (final row in items)
            if (row is Map) Map<String, dynamic>.from(row),
      ],
      message: message.isEmpty ? swapEmptyMessage : message,
      algorithmPickId: pick.isEmpty ? null : pick,
      relaxedPlanFilter: body['relaxed_plan_filter'] == true,
    );
  }

  final List<Map<String, dynamic>> items;
  final String message;
  final String? algorithmPickId;
  final bool relaxedPlanFilter;
}

/// [swapped] is true once Nest accepted the swap, even if a later call failed.
class SwapResult {
  const SwapResult({required this.swapped, this.error});

  final bool swapped;
  final String? error;

  bool get ok => swapped && error == null;
}

/// A swap Nest accepted that the app has not loaded yet.
class _PendingSwap {
  _PendingSwap({
    required this.sessionId,
    required this.rowId,
    required this.response,
    required this.redo,
  });

  final String sessionId;
  final String rowId;
  final Map<String, dynamic> response;
  bool redo;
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
  _PendingSwap? _pendingSwap;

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
          _pendingSwap = null;
          _restoreCurrentIndex(nest, local);
          _keepSetCounts(nest, local);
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
        local.remoteSessionId == nest.remoteSessionId) {
      var index = nest.exerciseIds.indexOf(local.currentId ?? '');
      if (index < 0) index = local.currentIndex;
      if (index >= 0 &&
          index < nest.exerciseIds.length &&
          nest.outcomes[nest.exerciseIds[index]] == ExerciseOutcome.pending) {
        nest.currentIndex = index;
        return;
      }
    }
    final pending = nest.exerciseIds.indexWhere(
      (id) => nest.outcomes[id] == ExerciseOutcome.pending,
    );
    if (pending >= 0) nest.currentIndex = pending;
  }

  /// Nest hears about a new set count only with the log, so a row that is
  /// still open keeps the count picked on this phone.
  void _keepSetCounts(ActiveSession nest, ActiveSession? local) {
    if (local == null ||
        local.remoteSessionId == null ||
        local.remoteSessionId != nest.remoteSessionId) {
      return;
    }
    for (final id in nest.exerciseIds) {
      final kept = local.byExerciseId[id];
      final next = nest.byExerciseId[id];
      if (kept == null ||
          next == null ||
          kept.sets.isEmpty ||
          kept.sets.length == kept.originalSetCount ||
          kept.originalSetCount != next.originalSetCount ||
          nest.outcomes[id] != ExerciseOutcome.pending ||
          next.doneCount > 0 ||
          workoutCatalogId(local.exercisesById[id]) !=
              workoutCatalogId(nest.exercisesById[id])) {
        continue;
      }
      _resizeSets(next, kept.sets.length);
    }
  }

  static void _resizeSets(ExerciseSessionState row, int count) {
    while (row.sets.length > count) {
      row.sets.removeLast();
    }
    while (row.sets.length < count) {
      row.sets.add(SetLog(reps: row.targetReps));
    }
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
            _keepSetCounts(nest, existing);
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
      state = state.copyWith(session: nest, clearRest: true);
      return nest;
    }

    final session = _buildLocalSession(visible, startIndex: startIndex);
    await _persist(session);
    state = state.copyWith(session: session, clearRest: true);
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
      state = state.copyWith(session: nest, clearRest: true);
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
    _PendingSwap? swap,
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
        // On a logged row planned_sets is the number of logged sets.
        final logs = map['set_logs'];
        final logged = (int.tryParse('${map['logged_sets']}') ?? 0) > 0 ||
            (logs is List && logs.isNotEmpty);
        map['sets'] = (logged ? null : map['planned_sets']) ??
            map['plan_sets'] ??
            map['sets'] ??
            3;
        map['reps'] = map['plan_reps_max'] ?? map['reps'];
        // Prefer Nest plan_block for Floor / Cardio / Pro labeling.
        if (map['block'] == null && map['plan_block'] != null) {
          map['block'] = map['plan_block'];
          map['category'] = map['plan_block'];
        }
        if (swap != null && '${map['id']}' == swap.rowId) {
          _applySwapForm(map, swap.response);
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

  /// Puts the sets, reps, hold and rest from `POST swap` on the reloaded row.
  /// Nest fills an empty field from the old exercise, so only the fields of
  /// the new form are taken.
  static void _applySwapForm(
    Map<String, dynamic> row,
    Map<String, dynamic> response,
  ) {
    void put(String from, List<String> keys) {
      final value = response[from];
      if (value == null) return;
      for (final key in keys) {
        row[key] = value;
      }
    }

    put('rest_set_sec', const ['rest_set_sec']);
    put('rest_after_sec', const ['rest_after_sec']);
    if (workoutIsCardio(row)) return;
    put('sets', const ['sets', 'plan_sets', 'planned_sets']);
    if (workoutIsHold(row)) {
      put('hold_seconds', const ['hold_seconds', 'plan_hold_seconds']);
      return;
    }
    put('reps_min', const ['reps_min', 'plan_reps_min']);
    put('reps_max', const ['reps', 'reps_max', 'plan_reps_max']);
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
    final firstSet = exState.doneCount == 1 && !allDone;
    unawaited(
      _syncNestLog(session, id, outcome: allDone ? 'done' : null).then((_) {
        if (firstSet) return _softNest(_reloadCustomiseFlags);
      }),
    );
    return kind;
  }

  /// Takes only the Customise flags from today's rows. Nest marks a row done
  /// from its first set, so sets and outcome stay as they are on this phone.
  Future<void> _reloadCustomiseFlags() async {
    final remote = state.session?.remoteSessionId;
    if (remote == null || remote.isEmpty) return;
    final raw =
        await ref.read(pocketMemberRepositoryProvider).fetchTodaySession();
    if (!ref.mounted) return;
    final live = state.session;
    final sessionRaw = raw['session'];
    final rows = raw['exercises'];
    if (live == null ||
        live.remoteSessionId != remote ||
        sessionRaw is! Map ||
        '${sessionRaw['id']}' != remote ||
        rows is! List) {
      return;
    }
    for (final row in rows.whereType<Map>()) {
      final mine = live.exercisesById['${row['id']}'];
      if (mine == null ||
          workoutCatalogId(mine) !=
              workoutCatalogId(Map<String, dynamic>.from(row))) {
        continue;
      }
      for (final key in customiseFlagKeys) {
        if (row[key] != null) mine[key] = row[key];
      }
    }
    await _persist(live);
    if (!ref.mounted || !identical(state.session, live)) return;
    state = state.copyWith(session: live);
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

  /// Rows other than [exceptId] with a changed set count.
  int _otherSetChanges(ActiveSession session, String exceptId) {
    var changed = 0;
    for (final id in session.exerciseIds) {
      if (id == exceptId || !customiseFlags(id).canAdjustSets) continue;
      final st = session.byExerciseId[id];
      if (st != null && st.sets.length != st.originalSetCount) changed++;
    }
    return changed;
  }

  int strengthCount() {
    final session = state.session;
    if (session == null) return 0;
    return session.exerciseIds
        .where((id) => customiseFlags(id).canAdjustSets)
        .length;
  }

  int setAdjustCap() {
    final n = strengthCount();
    if (n <= 0) return 1;
    final half = (n / 2).floor();
    return half < 1 ? 1 : half;
  }

  /// What the Customise exercise slider may show for this row.
  CustomiseFlags customiseFlags(String? rowId) => CustomiseFlags.of(
        state.session?.exercisesById[rowId],
        logged: swapSkipClosed(rowId),
      );

  /// Nest's minimum, or more when later sets are already done.
  int minSetCount(String? rowId) {
    final min = customiseFlags(rowId).setsMin;
    final sets = state.session?.byExerciseId[rowId]?.sets ?? const <SetLog>[];
    final done = sets.lastIndexWhere((s) => s.status == SetStatus.done) + 1;
    return done > min ? done : min;
  }

  /// Changes the open exercise to [count] sets. Returns why not, or null.
  Future<String?> setSetCount(int count) async {
    final session = state.session;
    final id = session?.currentId;
    final st = session?.byExerciseId[id];
    if (session == null || id == null || st == null) {
      return 'No exercise is open.';
    }
    if (count == st.sets.length) return null;
    if (!customiseFlags(id).canAdjustSets) {
      return 'Sets cannot be changed for this exercise.';
    }
    final min = minSetCount(id);
    if (count < min) return 'At least $min ${min == 1 ? 'set' : 'sets'}.';
    if (count != st.originalSetCount &&
        _otherSetChanges(session, id) >= setAdjustCap()) {
      return 'Set-adjust limit reached for today (${setAdjustCap()})';
    }
    _resizeSets(st, count);
    await _persist(session);
    state = state.copyWith(session: session);
    return null;
  }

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
        throw ApiFailure(sessionRowMissingMessage);
      }
      skipRes = await ref.read(pocketMemberRepositoryProvider).skipNestExercise(
            remote,
            sexId,
            confirmHalf: confirmHalf,
          );
    }
    lastSkipOfferSwap = skipRes['offer_swap'] == true;
    final live = state.session ?? session;
    final skipId = live.outcomes.containsKey(id) ? id : (sexId ?? id);
    live.outcomes[skipId] = ExerciseOutcome.skipped;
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
          _keepSetCounts(nest, session);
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

  /// Swap and Skip close once a set or hold is logged, or the row is done.
  bool swapSkipClosed(String? rowId) {
    final session = state.session;
    if (session == null || rowId == null) return false;
    if (session.outcomes[rowId] == ExerciseOutcome.completed) return true;
    return (session.byExerciseId[rowId]?.doneCount ?? 0) > 0;
  }

  /// Nest list for this row. Throws [ApiFailure] with the message to show.
  Future<SwapOptionsResult> swapOptionsFor(String rowId) async {
    final remote = state.session?.remoteSessionId;
    final sexId = await ensureSessionExerciseId(rowId);
    if (remote == null || remote.isEmpty || sexId == null) {
      throw ApiFailure(sessionRowMissingMessage);
    }
    return SwapOptionsResult.fromPayload(
      await ref
          .read(pocketMemberRepositoryProvider)
          .fetchSwapOptions(remote, sexId),
    );
  }

  /// Nest accepted a swap for this row, but today's session did not reload.
  bool hasUnloadedSwap(String? rowId) {
    final pending = _pendingSwap;
    final session = state.session;
    if (pending == null || session == null || rowId == null) return false;
    return pending.sessionId == session.remoteSessionId &&
        (pending.rowId == rowId ||
            pending.rowId == session.sessionExerciseIdFor(rowId));
  }

  /// Swaps one row in Nest, then loads today's session and stays on that row.
  /// With [redo] the skipped row opens again today (Rule 15).
  Future<SwapResult> swapExercise(
    String rowId, {
    required String reason,
    required String replacementId,
    bool redo = false,
  }) async {
    if (!redo && swapSkipClosed(rowId)) {
      return const SwapResult(swapped: false, error: swapSkipClosedMessage);
    }
    final remote = state.session?.remoteSessionId;
    try {
      final sexId = await ensureSessionExerciseId(rowId);
      if (remote == null || remote.isEmpty || sexId == null) {
        return const SwapResult(
          swapped: false,
          error: sessionRowMissingMessage,
        );
      }
      final response =
          await ref.read(pocketMemberRepositoryProvider).swapNestExercise(
                remote,
                sexId,
                reason: reason,
                exerciseId: replacementId,
              );
      _pendingSwap = _PendingSwap(
        sessionId: remote,
        rowId: sexId,
        response: response,
        redo: redo,
      );
    } on ApiFailure catch (e) {
      return SwapResult(swapped: false, error: e.message);
    }
    return loadSwappedExercise();
  }

  /// Finishes a swap Nest already accepted. Never posts the swap again.
  Future<SwapResult> loadSwappedExercise() async {
    final pending = _pendingSwap;
    if (pending == null) {
      return const SwapResult(swapped: false, error: sessionRowMissingMessage);
    }
    final repo = ref.read(pocketMemberRepositoryProvider);
    String? redoError;
    if (pending.redo) {
      try {
        await repo.redoNestExercise(pending.sessionId, pending.rowId);
      } on ApiFailure catch (e) {
        // The row stays skipped; Redo is still on the pause screen.
        redoError = e.message;
      }
      pending.redo = false;
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final nest = _sessionFromNestPayload(
          await repo.fetchTodaySession(),
          swap: pending,
        );
        final index = nest?.exerciseIds.indexOf(pending.rowId) ?? -1;
        if (nest == null || index < 0) continue;
        _keepOtherRows(nest, pending.rowId);
        nest.currentIndex = index;
        _pendingSwap = null;
        await _persist(nest);
        state = state.copyWith(session: nest, clearRest: true);
        return SwapResult(swapped: true, error: redoError);
      } on ApiFailure {
        continue;
      }
    }
    return SwapResult(
      swapped: true,
      error: redoError ?? swapReloadFailedMessage,
    );
  }

  /// Keeps typed sets and a finish or skip Nest has not saved yet.
  void _keepOtherRows(ActiveSession nest, String swappedId) {
    final local = state.session;
    if (local == null || local.remoteSessionId != nest.remoteSessionId) return;
    for (final id in nest.exerciseIds) {
      if (id == swappedId) continue;
      final kept = local.byExerciseId[id];
      if (kept == null ||
          workoutCatalogId(local.exercisesById[id]) !=
              workoutCatalogId(nest.exercisesById[id])) {
        continue;
      }
      nest.byExerciseId[id] = kept;
      final outcome = local.outcomes[id];
      if (outcome != null && nest.outcomes[id] == ExerciseOutcome.pending) {
        nest.outcomes[id] = outcome;
      }
    }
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
      _keepSetCounts(nest, session);
      await _persist(nest);
      state = state.copyWith(session: nest);
      final mapped = nest.sessionExerciseIdFor(exerciseId);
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
