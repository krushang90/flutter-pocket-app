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
    // Nest GeneratePlanDto is whitelist-only — no experience/favourites.
    expect(body.containsKey('experience'), isFalse);
    expect(body.containsKey('favourites'), isFalse);
  });

  test('buildPlanGeneratePayload does not send favourites (forbidNonWhitelisted)', () {
    final body = buildPlanGeneratePayload(
      profile: {'goal': 'fat_loss'},
      runtime: {
        'runtime': {
          'favourites': ['Old Favourite'],
        },
      },
      favourites: const ['Push-ups'],
    );

    expect(body.containsKey('favourites'), isFalse);
    expect(body['goal'], 'fat_loss');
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
    expect(body.containsKey('experience'), isFalse);
    expect(body['duration_min'], 35);
  });

  test('custom plan fields only when plan_type is custom', () {
    final body = buildPlanGeneratePayload(
      prefs: const Final9Prefs(
        goal: 'Stay Fit',
        planType: 'custom',
        sessionMinutes: 45,
      ),
      customPlan: {
        'custom_area': 'full_body',
        'custom_consent': true,
        'custom_days': [
          {
            'day_no': 1,
            'muscle_codes': ['chest'],
            'session_kind': 'core_equip',
          },
          {
            'day_no': 2,
            'muscle_codes': ['legs'],
            'session_kind': 'core_equip',
          },
          {
            'day_no': 3,
            'muscle_codes': ['back'],
            'session_kind': 'core_equip',
          },
        ],
      },
    );

    expect(body['plan_type'], 'custom');
    expect(body['custom_consent'], isTrue);
    expect(body['custom_days'], isA<List>());
    expect((body['custom_days'] as List).length, 3);
    expect(customPlanIsGenerateReady({
      'custom_consent': true,
      'custom_days': body['custom_days'],
    }), isTrue);
  });

  test('custom consent maps Nest consent and keeps biceps codes', () {
    expect(
      customPlanIsGenerateReady({
        'consent': true,
        'custom_days': [
          {'day_no': 1, 'muscle_codes': ['chest']},
          {'day_no': 2, 'muscle_codes': ['legs']},
          {'day_no': 3, 'muscle_codes': ['back']},
        ],
      }),
      isTrue,
    );
    expect(muscleLabelToCode('Biceps'), 'biceps');
    expect(muscleLabelToCode('Triceps'), 'triceps');
    expect(muscleLabelToCode('Forearms'), 'forearms');
    expect(customShouldersForbidden(['shoulders', 'back']), isTrue);
    expect(customShouldersForbidden(['shoulders', 'biceps']), isTrue);
    expect(customShouldersForbidden(['shoulders', 'arms']), isTrue);
    expect(customShouldersForbidden(['shoulders', 'triceps']), isFalse);
    expect(customShouldersForbidden(['shoulders', 'forearms']), isFalse);
    expect(customShouldersForbidden(['shoulders', 'abs']), isFalse);
    expect(
      normalizeCustomPlanMap({'consent': true})['custom_consent'],
      isTrue,
    );
  });

  test('validateCustomDaysBeforeSave matches Nest 7d layout', () {
    final days = [
      for (var n = 1; n <= 7; n++)
        {
          'day_no': n,
          'muscle_codes': switch (n) {
            1 => ['chest', 'triceps'],
            2 => ['legs'],
            3 => ['back', 'biceps'],
            4 => ['shoulders', 'abs'],
            5 => ['forearms'],
            6 => ['back'],
            7 => ['shoulders'],
            _ => <String>[],
          },
        },
    ];
    expect(
      validateCustomDaysBeforeSave(
        customDays: days,
        goalLabel: 'Stay Fit',
        area: 'full_body',
      ),
      isNull,
    );
    expect(
      validateCustomDaysBeforeSave(
        customDays: [
          {'day_no': 1, 'muscle_codes': ['chest']},
          {'day_no': 2, 'muscle_codes': []},
          {'day_no': 3, 'muscle_codes': ['legs']},
        ],
        goalLabel: 'Stay Fit',
        area: 'full_body',
      ),
      contains('Day 2'),
    );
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
