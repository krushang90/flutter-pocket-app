import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/features/home/data/plan_generate_payload.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';

void main() {
  test('buildPlanGeneratePayload merges prefs over profile', () {
    final body = buildPlanGeneratePayload(
      profile: {
        'goal': 'muscle_gain',
        'experience': 'intermediate',
        'gender': 'female',
        'session_minutes': 30,
        'injuries': ['Knee'],
      },
      prefs: const Final9Prefs(
        goal: 'Belly fat lose',
        sessionMinutes: 40,
        injuries: ['Shoulder', 'None'],
        planType: 'push_pull',
      ),
    );

    expect(body['goal'], 'fat_loss');
    expect(body['experience'], 'intermediate');
    expect(body['gender'], 'female');
    expect(body['session_minutes'], 40);
    expect(body['plan_type'], 'push_pull');
    expect(body['injuries'], containsAll(['Shoulder', 'Knee']));
    expect(body['injuries'], isNot(contains('None')));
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

    expect(body['goal'], 'general');
    expect(body['session_minutes'], 45);
    expect(body['injuries'], isEmpty);
  });

  test('onboarding profile wins when prefs is null', () {
    final body = buildPlanGeneratePayload(
      profile: {
        'profile': {
          'goal': 'fat_loss',
          'experience': 'advanced',
          'gender': 'female',
          'session_minutes': 35,
          'injuries': ['Knee'],
        },
      },
      prefs: null,
    );

    expect(body['goal'], 'fat_loss');
    expect(body['experience'], 'advanced');
    expect(body['gender'], 'female');
    expect(body['session_minutes'], 35);
    expect(body['injuries'], ['Knee']);
    expect(body.containsKey('plan_type'), isFalse);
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
