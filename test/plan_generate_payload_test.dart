import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/features/home/data/plan_generate_payload.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';

void main() {
  test('buildPlanGeneratePayload merges prefs over profile for Nest', () {
    final body = buildPlanGeneratePayload(
      profile: {
        'goal': 'muscle_building',
        'experience': 'intermediate',
        'gender': 'female',
        'session_minutes': 30,
      },
      prefs: const Final9Prefs(
        goal: 'Fat Loss',
        sessionMinutes: 40,
        injuries: ['Shoulder', 'None'],
        planType: 'full_body',
        cardioEnabled: true,
        proWorkoutEnabled: false,
      ),
    );

    expect(body['goal'], 'fat_loss');
    expect(body['plan_type'], 'full_body');
    expect(body['duration_min'], 40);
    expect(body['cardio_extra_on'], isTrue);
    expect(body['pro_workout_on'], isFalse);
    expect(body['experience'], 'intermediate');
  });

  test('buildPlanGeneratePayload sends the local favourites list', () {
    final body = buildPlanGeneratePayload(
      profile: {'goal': 'fat_loss'},
      runtime: {
        'runtime': {
          'favourites': ['Old Favourite'],
        },
      },
      favourites: const ['Push-ups'],
    );

    expect(body['favourites'], ['Push-ups']);
  });

  test('buildPlanGeneratePayload uses profile defaults without prefs', () {
    final body = buildPlanGeneratePayload(
      profile: {
        'profile': {
          'goals': ['Keep fit and active'],
          'experience': 'beginner',
          'gender': 'male',
        },
      },
    );

    expect(body['goal'], 'stay_fit');
    expect(body['duration_min'], 45);
    expect(body['plan_type'], 'full_body');
  });

  test('onboarding profile wins when prefs is null', () {
    final body = buildPlanGeneratePayload(
      profile: {
        'profile': {
          'goal': 'fat_loss',
          'experience': 'advanced',
          'gender': 'female',
          'session_minutes': 35,
        },
      },
      prefs: null,
    );

    expect(body['goal'], 'fat_loss');
    expect(body['experience'], 'advanced');
    expect(body['duration_min'], 35);
  });

  test('buildPlanVerifyPayload never empty and prefers plan id', () {
    final body = buildPlanVerifyPayload({
      'plan': {'id': 'plan-123', 'title': 'Week 1'},
    });
    expect(body['plan_id'], 'plan-123');
    expect(body['plan'], isA<Map>());
    expect(body.isNotEmpty, isTrue);

    final fallback = buildPlanVerifyPayload({'ok': true});
    expect(fallback.containsKey('result'), isTrue);
    expect(fallback.isNotEmpty, isTrue);
  });
}
