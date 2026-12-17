/// Local fixtures for MockAuth / demo token — UI review without live JWT.
abstract final class DemoMemberData {
  static Map<String, dynamic> stats({String range = 'week'}) => {
        'stats': {
          'streak': 3,
          'current_streak': 3,
          'week_activity': [40.0, 0, 55, 30, 70, 20, 0],
          'range': range,
        },
      };

  static Map<String, dynamic> runtime() => {
        'runtime': {
          'equip_setup_complete': true,
          'plan_generation_complete': true,
          'plan_snapshot': planBody(),
        },
      };

  static Map<String, dynamic> profile() => {
        'profile': {
          'full_name': 'Demo User',
          'onboarding_complete': true,
          'goal': 'muscle',
          'experience': 'intermediate',
          'gender': 'male',
          'height_cm': 175,
          'weight_kg': 72,
          'city': 'Indore',
          'area': 'Vijay Nagar',
          'session_minutes': 45,
        },
      };

  static Map<String, dynamic> plans() => {
        'plan': planBody(),
        'plans': [planBody()],
      };

  /// Billing catalog (RN `MOCK_HOME_PLANS`) — not workout plan days.
  static Map<String, dynamic> billingPlans() => {
        'plans': [
          {
            'id': 'mock-plan-monthly',
            'code': 'monthly',
            'name': 'Home Monthly',
            'billing_period': 'monthly',
            'price_inr': 499,
            'description': 'Full Home Workout access billed monthly',
          },
          {
            'id': 'mock-plan-annual',
            'code': 'annual',
            'name': 'Home Annual',
            'billing_period': 'annual',
            'price_inr': 3999,
            'description':
                'Full Home Workout access billed yearly (2 months free)',
          },
        ],
      };

  static Map<String, dynamic> planBody() => {
        'id': 'demo-plan-1',
        'name': 'Demo Full Body',
        'days': [
          {
            'name': 'Day 1 · Push',
            'exercises': [
              {
                'name': 'Push-ups',
                'sets': 3,
                'reps': '12',
                'muscle': 'Chest',
                'kcal': 45,
              },
              {
                'name': 'Dumbbell Shoulder Press',
                'sets': 3,
                'reps': '10',
                'muscle': 'Shoulders',
                'kcal': 50,
              },
              {
                'name': 'Tricep Dips',
                'sets': 3,
                'reps': '12',
                'muscle': 'Triceps',
                'kcal': 35,
              },
            ],
          },
          {
            'name': 'Day 2 · Pull',
            'exercises': [
              {
                'name': 'Pull-ups',
                'sets': 3,
                'reps': '8',
                'muscle': 'Back',
                'kcal': 55,
              },
              {
                'name': 'Dumbbell Row',
                'sets': 3,
                'reps': '12',
                'muscle': 'Back',
                'kcal': 48,
              },
            ],
          },
          {
            'name': 'Day 3 · Legs + Abs',
            'exercises': [
              {
                'name': 'Leg Press',
                'sets': 3,
                'reps': '10-12',
                'muscle': 'Quads · Glutes · Adductors',
                'category': 'equipment',
                'detail': '3 x 12',
                'kcal': 60,
              },
              {
                'name': 'Walking Lunges',
                'sets': 3,
                'reps': '10',
                'muscle': 'Legs',
                'category': 'equipment',
                'detail': '3 x 10',
                'kcal': 50,
              },
              {
                'name': 'Calf Raise',
                'sets': 3,
                'reps': '12',
                'muscle': 'Legs',
                'category': 'equipment',
                'detail': '3 x 12',
                'kcal': 30,
              },
              {
                'name': 'Leg Curl Machine',
                'sets': 3,
                'reps': '10-12',
                'muscle': 'Legs',
                'category': 'equipment',
                'detail': '3 x 10-12',
                'kcal': 40,
              },
              {
                'name': 'Crunch',
                'sets': 3,
                'reps': '20',
                'muscle': 'Abs',
                'category': 'core',
                'detail': '3 x 20',
                'kcal': 20,
              },
              {
                'name': 'Elbow Side Plank',
                'sets': 3,
                'reps': '45 s L · 45 s R · 60 s L',
                'muscle': 'Abs',
                'category': 'core',
                'detail': '45 s L · 45 s R · 60 s L',
                'hold': true,
                'kcal': 18,
              },
              {
                'name': 'Back Extension',
                'sets': 3,
                'reps': '20',
                'muscle': 'Abs',
                'category': 'core',
                'detail': '3 x 20',
                'kcal': 22,
              },
              {
                'name': 'Treadmill',
                'sets': 1,
                'reps': '15 min',
                'muscle': 'Cardio',
                'category': 'cardio',
                'detail': '15 min',
                'kcal': 110,
              },
              {
                'name': 'Quadriceps Stretch',
                'sets': 1,
                'reps': '30 s L + 5 s + 30 s R',
                'muscle': 'Legs',
                'category': 'pro',
                'detail': '30 s L + 5 s + 30 s R',
                'kcal': 4,
              },
              {
                'name': 'Standing Toe Reach Stretch',
                'sets': 1,
                'reps': '30 s',
                'muscle': 'Legs',
                'category': 'pro',
                'detail': '30 s',
                'kcal': 3,
              },
              {
                'name': 'Oblique Muscle & Back Stretch',
                'sets': 1,
                'reps': '30 s L + 5 s + 30 s R',
                'muscle': 'Abs',
                'category': 'pro',
                'detail': '30 s L + 5 s + 30 s R',
                'kcal': 3,
              },
              {
                'name': 'Abs & Lumbar Area Muscle Stretch',
                'sets': 1,
                'reps': '30 s',
                'muscle': 'Abs',
                'category': 'pro',
                'detail': '30 s',
                'kcal': 3,
              },
            ],
          },
        ],
      };

  static Map<String, dynamic> equipment() => {
        'equipment': [
          {
            'id': 'demo-eq-1',
            'name': 'Dumbbells',
            'category': 'weights',
          },
          {
            'id': 'demo-eq-2',
            'name': 'Resistance Band',
            'category': 'bands',
          },
          {
            'id': 'demo-eq-3',
            'name': 'Yoga Mat',
            'category': 'floor',
          },
        ],
      };

  static Map<String, dynamic> attendance() => {
        'attendance': [
          {
            'id': 'demo-att-1',
            'date': DateTime.now()
                .subtract(const Duration(days: 1))
                .toIso8601String(),
            'status': 'checked_in',
            'gym_name': 'Demo Gym',
          },
        ],
      };

  static Map<String, dynamic> attendanceQr() {
    final expires = DateTime.now().add(const Duration(seconds: 90));
    return {
      'token': 'demo-qr-${DateTime.now().millisecondsSinceEpoch}',
      'payload':
          'pocket-demo-checkin:${DateTime.now().millisecondsSinceEpoch}',
      'expires_at': expires.toIso8601String(),
      'expires_in': 90,
    };
  }

  static Map<String, dynamic> notifications() => {
        'notifications': [
          {
            'id': 'demo-n1',
            'title': 'Welcome to Pocket',
            'body': 'Demo mode — live API not required for UI review.',
            'read': false,
          },
        ],
      };
}
