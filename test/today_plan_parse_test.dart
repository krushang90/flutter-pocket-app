import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/workout/domain/exercise_view.dart';

void main() {
  test('week calendar days are not treated as plan days', () {
    final week = {
      'ok': true,
      'days': [
        {'date': '2026-12-19', 'weekday': 6, 'status': 'rest'},
      ],
    };
    final plans = {
      'plan': {'id': 'p1'},
      'days': [
        {
          'day_index': 1,
          'is_rest': false,
          'session_kind': 'upper',
          'workout_plan_exercises': [
            {'exercise_name': 'Bench Press', 'sets': 3, 'reps_max': 10},
          ],
        },
        {
          'day_index': 6,
          'is_rest': true,
          'session_kind': 'rest',
          'workout_plan_exercises': [],
        },
      ],
    };

    final mergedWrong = {...plans, ...week};
    // After the dashboard fix, callers must extract plan days from /plans/active only.
    final planDays = extractPlanDays(plans);
    expect(planDays.length, 2);
    expect(planDays.first['exercises'], isNotEmpty);

    final overwritten = extractPlanDays(mergedWrong);
    // Week rows have no exercises / day_index; they must not be used as the plan.
    expect(overwritten.any((d) => d['date'] != null && d['status'] != null), isTrue);
    expect(extractPlanDays(plans).any((d) => d['day_index'] == 6 && planDayIsRest(d)), isTrue);
  });

  test('calendar Saturday maps to plan day 6 rest', () {
    final days = extractPlanDays({
      'days': [
        for (var i = 1; i <= 5; i++)
          {
            'day_index': i,
            'is_rest': false,
            'workout_plan_exercises': [
              {'exercise_name': 'Row', 'sets': 3},
            ],
          },
        {'day_index': 6, 'is_rest': true, 'session_kind': 'rest'},
        {'day_index': 7, 'is_rest': true, 'session_kind': 'rest'},
      ],
    });
    expect(planDayIsRest(days[5]), isTrue);
    expect(days[5]['day_index'], 6);
  });

  test('archived-plan session does not match the new active plan', () {
    expect(
      sessionMatchesActivePlan(
        {'id': 's1', 'plan_id': 'old-plan'},
        'new-plan',
      ),
      isFalse,
    );
    expect(
      sessionMatchesActivePlan(
        {'id': 's2', 'plan_id': 'new-plan'},
        'new-plan',
      ),
      isTrue,
    );
  });

  test('ExerciseView drops placehold.co URLs', () {
    final view = ExerciseView.fromMap({
      'name': 'AB Machine',
      'image_url': 'https://placehold.co/400x400/png?text=Bench',
    });
    expect(view.imageUrl, isNull);
  });

  test('ExerciseView keeps real network image_url', () {
    const url = 'https://example.supabase.co/storage/equipment/ab-machine.webp';
    final view = ExerciseView.fromMap({
      'name': 'AB Machine',
      'image_url': url,
    });
    expect(view.imageUrl, url);
  });

  test('ExerciseView builds sets x reps from reps_min/reps_max', () {
    final view = ExerciseView.fromMap({
      'name': 'Bench Press',
      'sets': 3,
      'reps_min': 8,
      'reps_max': 12,
    });
    expect(view.detailsLine, '3 x 8-12');
  });

  test('ExerciseView prefers figure_url over image_url for thumbs', () {
    const equipUrl =
        'https://example.supabase.co/storage/v1/object/public/equipment/bench.webp';
    const figureUrl =
        'https://example.supabase.co/storage/v1/object/public/exercise-figures/_muscle/chest.webp';
    final view = ExerciseView.fromMap({
      'name': 'Bench Press',
      'image_url': equipUrl,
      'figure_url': figureUrl,
    });
    expect(view.imageUrl, figureUrl);
  });

  test('extractExercises normalizes plan row reps for W01', () {
    final rows = extractExercises(
      {
        'days': [
          {
            'day_index': 1,
            'is_rest': false,
            'workout_plan_exercises': [
              {
                'exercise_name': 'Chest Press',
                'sets': 4,
                'reps_min': 10,
                'reps_max': 10,
              },
            ],
          },
        ],
      },
      dayIndex: 1,
    );
    expect(rows, isNotEmpty);
    expect(rows.first['reps'], '10');
    expect(
      ExerciseView.fromMap(rows.first).detailsLine,
      '4 x 10',
    );
  });
}
