enum ExerciseOutcome { pending, completed, skipped, notDoneClosed }

ExerciseOutcome parseExerciseOutcome(dynamic raw) {
  final value = '${raw ?? ''}'.trim().toLowerCase();
  switch (value) {
    case 'done':
    case 'completed':
      return ExerciseOutcome.completed;
    case 'skipped':
      return ExerciseOutcome.skipped;
    case 'not_done_closed':
    case 'notdoneclosed':
      return ExerciseOutcome.notDoneClosed;
    default:
      return ExerciseOutcome.pending;
  }
}

String exerciseOutcomeLabel(ExerciseOutcome outcome) {
  switch (outcome) {
    case ExerciseOutcome.completed:
      return 'Done';
    case ExerciseOutcome.skipped:
      return 'Skipped';
    case ExerciseOutcome.notDoneClosed:
      return 'Not done';
    case ExerciseOutcome.pending:
      return 'Remaining';
  }
}

/// Weighted sets use Nest `default_weight_kg`. Explicit null stays empty.
/// Missing field falls back to 5 kg.
double? starterWeightKg(Map<String, dynamic> exercise) {
  if (exercise.containsKey('default_weight_kg')) {
    final raw = exercise['default_weight_kg'];
    if (raw == null) return null;
    final text = '$raw'.trim();
    if (text.isEmpty || text == 'null') return null;
    if (raw is num) return raw.toDouble();
    return double.tryParse(text);
  }
  return 5;
}

void applySetLogs(ExerciseSessionState state, dynamic logs) {
  if (logs is! List) return;
  for (final row in logs.whereType<Map>()) {
    final map = Map<String, dynamic>.from(row);
    final setNo = map['set_no'] is num
        ? (map['set_no'] as num).toInt()
        : int.tryParse('${map['set_no'] ?? ''}');
    if (setNo == null || setNo < 1 || setNo > state.sets.length) continue;
    final set = state.sets[setNo - 1];
    if (map['reps'] != null && '${map['reps']}'.trim().isNotEmpty) {
      set.reps = '${map['reps']}';
    }
    final weight = map['weight_kg'] ?? map['weightKg'];
    if (weight is num) {
      set.weightKg = weight.toDouble();
    } else if (weight != null && '$weight'.trim().isNotEmpty) {
      set.weightKg = double.tryParse('$weight') ?? set.weightKg;
    }
    set.status = SetStatus.done;
  }
}

void copyRemainingUnfinishedSets(
  List<SetLog> sets,
  int fromIndex, {
  String? reps,
  double? weightKg,
  bool copyWeight = false,
}) {
  if (fromIndex < 0 || fromIndex >= sets.length) return;
  for (var i = fromIndex + 1; i < sets.length; i++) {
    if (sets[i].status == SetStatus.done) continue;
    if (reps != null) sets[i].reps = reps;
    if (copyWeight) sets[i].weightKg = weightKg;
  }
}

enum SetStatus { pending, done }

enum RestKind { setRest, exerciseRest }

class SetLog {
  SetLog({
    this.reps = '',
    this.weightKg,
    this.status = SetStatus.pending,
  });

  String reps;
  double? weightKg;
  SetStatus status;

  Map<String, dynamic> toJson() => {
        'reps': reps,
        'weightKg': weightKg,
        'status': status.name,
      };

  factory SetLog.fromJson(Map<String, dynamic> json) {
    return SetLog(
      reps: '${json['reps'] ?? ''}',
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      status: SetStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => SetStatus.pending,
      ),
    );
  }

  SetLog copy() => SetLog(reps: reps, weightKg: weightKg, status: status);
}

class ExerciseSessionState {
  ExerciseSessionState({
    required this.sets,
    required this.targetReps,
    int? originalSetCount,
  }) : originalSetCount = originalSetCount ?? sets.length;

  final List<SetLog> sets;
  final String targetReps;
  final int originalSetCount;

  int get doneCount => sets.where((s) => s.status == SetStatus.done).length;

  Map<String, dynamic> toJson() => {
        'sets': sets.map((s) => s.toJson()).toList(),
        'targetReps': targetReps,
        'originalSetCount': originalSetCount,
      };

  factory ExerciseSessionState.fromJson(Map<String, dynamic> json) {
    final raw = json['sets'];
    final sets = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => SetLog.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <SetLog>[];
    return ExerciseSessionState(
      sets: sets,
      targetReps: '${json['targetReps'] ?? ''}',
      originalSetCount: (json['originalSetCount'] as num?)?.toInt(),
    );
  }
}

class ActiveSession {
  ActiveSession({
    required this.date,
    required this.exerciseIds,
    required this.exercisesById,
    required this.outcomes,
    required this.byExerciseId,
    required this.currentIndex,
    this.remoteSessionId,
  });

  final String date;
  List<String> exerciseIds;
  Map<String, Map<String, dynamic>> exercisesById;
  Map<String, ExerciseOutcome> outcomes;
  Map<String, ExerciseSessionState> byExerciseId;
  int currentIndex;

  /// Nest `workout_sessions.id` when started via `POST /sessions/start`.
  String? remoteSessionId;

  String? get currentId =>
      exerciseIds.isEmpty ? null : exerciseIds[currentIndex.clamp(0, exerciseIds.length - 1)];

  Map<String, dynamic>? get currentExercise {
    final id = currentId;
    return id == null ? null : exercisesById[id];
  }

  String? sessionExerciseIdFor(String exerciseId) {
    final ex = exercisesById[exerciseId];
    if (ex != null) {
      final sex = '${ex['session_exercise_id'] ?? ''}'.trim();
      if (sex.isNotEmpty) return sex;
      final rowId = '${ex['id'] ?? ''}'.trim();
      final catalog = '${ex['exercise_id'] ?? ''}'.trim();
      if (rowId.isNotEmpty && catalog.isNotEmpty && rowId != catalog) {
        return rowId;
      }
    }
    for (final row in exercisesById.values) {
      final sex = '${row['session_exercise_id'] ?? ''}'.trim();
      if (sex.isNotEmpty && sex == exerciseId) return sex;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'exerciseIds': exerciseIds,
        'exercisesById': exercisesById,
        'outcomes': outcomes.map((k, v) => MapEntry(k, v.name)),
        'byExerciseId':
            byExerciseId.map((k, v) => MapEntry(k, v.toJson())),
        'currentIndex': currentIndex,
        if (remoteSessionId != null) 'remoteSessionId': remoteSessionId,
      };

  factory ActiveSession.fromJson(Map<String, dynamic> json) {
    final ids = (json['exerciseIds'] as List? ?? const [])
        .map((e) => '$e')
        .toList();
    final exRaw = json['exercisesById'];
    final exercisesById = <String, Map<String, dynamic>>{};
    if (exRaw is Map) {
      for (final e in exRaw.entries) {
        if (e.value is Map) {
          exercisesById['${e.key}'] =
              Map<String, dynamic>.from(e.value as Map);
        }
      }
    }
    final outRaw = json['outcomes'];
    final outcomes = <String, ExerciseOutcome>{};
    if (outRaw is Map) {
      for (final e in outRaw.entries) {
        outcomes['${e.key}'] = parseExerciseOutcome(e.value);
      }
    }
    final byRaw = json['byExerciseId'];
    final byExerciseId = <String, ExerciseSessionState>{};
    if (byRaw is Map) {
      for (final e in byRaw.entries) {
        if (e.value is Map) {
          byExerciseId['${e.key}'] = ExerciseSessionState.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          );
        }
      }
    }
    final remote = '${json['remoteSessionId'] ?? ''}'.trim();
    return ActiveSession(
      date: '${json['date'] ?? ''}',
      exerciseIds: ids,
      exercisesById: exercisesById,
      outcomes: outcomes,
      byExerciseId: byExerciseId,
      currentIndex: (json['currentIndex'] as num?)?.toInt() ?? 0,
      remoteSessionId: remote.isEmpty ? null : remote,
    );
  }
}

class RestUi {
  RestUi({
    required this.kind,
    required this.endsAt,
    required this.totalSec,
    this.pausedLeft,
  });

  final RestKind kind;
  DateTime endsAt;
  int totalSec;
  int? pausedLeft;

  bool get paused => pausedLeft != null;

  int remainingSec([DateTime? now]) {
    if (pausedLeft != null) return pausedLeft! < 0 ? 0 : pausedLeft!;
    final n = now ?? DateTime.now();
    final left = endsAt.difference(n).inSeconds;
    return left < 0 ? 0 : left;
  }
}

String exerciseStableId(Map<String, dynamic> ex, int index) {
  final raw = ex['id'] ?? ex['exercise_id'] ?? ex['uuid'];
  if (raw != null && '$raw'.trim().isNotEmpty) return '$raw';
  final name = '${ex['name'] ?? ex['title'] ?? ex['exercise_name'] ?? 'ex'}';
  return 'idx_${index}_$name';
}

int? nextPendingExerciseIndex(ActiveSession session) {
  if (session.exerciseIds.isEmpty) return null;
  final start = session.currentIndex.clamp(0, session.exerciseIds.length - 1);
  for (var step = 1; step <= session.exerciseIds.length; step++) {
    final i = (start + step) % session.exerciseIds.length;
    final id = session.exerciseIds[i];
    if (session.outcomes[id] == ExerciseOutcome.pending) return i;
  }
  return null;
}

int? pendingExerciseIndexToOpen(ActiveSession session) {
  if (session.exerciseIds.isEmpty) return null;
  final current = session.currentIndex.clamp(0, session.exerciseIds.length - 1);
  final currentId = session.exerciseIds[current];
  if (session.outcomes[currentId] == ExerciseOutcome.pending) return current;
  return nextPendingExerciseIndex(session);
}
