enum ExerciseOutcome { pending, completed, skipped }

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
    if (ex == null) return null;
    final raw = ex['session_exercise_id'] ?? ex['id'];
    final id = '${raw ?? ''}'.trim();
    return id.isEmpty ? null : id;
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
        outcomes['${e.key}'] = ExerciseOutcome.values.firstWhere(
          (o) => o.name == '${e.value}',
          orElse: () => ExerciseOutcome.pending,
        );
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
  });

  final RestKind kind;
  DateTime endsAt;
  int totalSec;

  int remainingSec([DateTime? now]) {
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
