import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/features/workout/domain/active_session.dart';
import 'package:pocket_app/features/workout/domain/exercise_timer.dart';

void main() {
  test('backend outcomes map to Done Skipped Remaining and Not done', () {
    expect(parseExerciseOutcome('done'), ExerciseOutcome.completed);
    expect(parseExerciseOutcome('skipped'), ExerciseOutcome.skipped);
    expect(parseExerciseOutcome('pending'), ExerciseOutcome.pending);
    expect(parseExerciseOutcome('not_done_closed'), ExerciseOutcome.notDoneClosed);
    expect(exerciseOutcomeLabel(ExerciseOutcome.completed), 'Done');
    expect(exerciseOutcomeLabel(ExerciseOutcome.skipped), 'Skipped');
    expect(exerciseOutcomeLabel(ExerciseOutcome.pending), 'Remaining');
    expect(exerciseOutcomeLabel(ExerciseOutcome.notDoneClosed), 'Not done');
  });

  test('weighted sets use default_weight_kg or 5 kg and null stays empty', () {
    expect(starterWeightKg({'default_weight_kg': 7.5}), 7.5);
    expect(starterWeightKg({'default_weight_kg': null}), isNull);
    expect(starterWeightKg({'name': 'Bench Press'}), 5);
  });

  test('editing a set copies reps and weight to later unfinished sets', () {
    final sets = [
      SetLog(reps: '10', weightKg: 5, status: SetStatus.done),
      SetLog(reps: '10', weightKg: 5),
      SetLog(reps: '10', weightKg: 5),
    ];
    sets[1].reps = '12';
    sets[1].weightKg = 8;
    copyRemainingUnfinishedSets(
      sets,
      1,
      reps: '12',
      weightKg: 8,
      copyWeight: true,
    );
    expect(sets[0].reps, '10');
    expect(sets[0].weightKg, 5);
    expect(sets[2].reps, '12');
    expect(sets[2].weightKg, 8);
  });

  test('set rest clamps to 60 and exercise rest clamps to 90', () {
    expect(clampSetRestSeconds(90), 60);
    expect(clampSetRestSeconds(20), 30);
    expect(clampExerciseRestSeconds(120), 90);
    expect(clampExerciseRestSeconds(20), 30);
    expect(exerciseRestSecondsDefault, 90);
    expect(exerciseRestSecondsMax, 90);
    expect(restAfterSecondsForExercise({'rest_after_sec': 0}), 0);
    expect(restAfterSecondsForExercise({'rest_after_sec': 90}), 90);
    expect(
      restAfterSecondsForExercise({'block': 'cardio'}),
      0,
    );
  });

  test('set_logs hydrate completed sets', () {
    final state = ExerciseSessionState(
      sets: [
        SetLog(reps: '10', weightKg: 5),
        SetLog(reps: '10', weightKg: 5),
      ],
      targetReps: '10',
    );
    applySetLogs(state, [
      {'set_no': 1, 'reps': 12, 'weight_kg': 8},
    ]);
    expect(state.sets[0].status, SetStatus.done);
    expect(state.sets[0].reps, '12');
    expect(state.sets[0].weightKg, 8);
    expect(state.sets[1].status, SetStatus.pending);
  });
}
