import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/onboarding_store.dart';
import 'package:pocket_app/core/theme/app_theme.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/onboarding/data/onboarding_repository.dart';
import 'package:pocket_app/features/onboarding/domain/signup_draft.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_controller.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_flow_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Like an old cache: still sends the No equipment plan type.
class _OldCatalog implements CatalogRepository {
  @override
  bool get apiConfigured => true;

  @override
  Future<CatalogOptions> fetchOptions() async => const CatalogOptions(
        planTypes: [
          (value: 'full_body', label: 'Full Body'),
          (value: 'upper_body', label: 'Upper Body'),
          (value: 'lower_body', label: 'Lower Body'),
          (value: 'without_equipment', label: 'No equipment'),
          (value: 'custom', label: 'Custom'),
        ],
        sessionMinutes: [30, 45, 60, 75, 90],
      );

  @override
  Future<List<CatalogChoice>> fetchGoalOptions() async => const [
        (value: 'fat_loss', label: 'Fat Loss'),
        (value: 'stay_fit', label: 'Stay Fit'),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GenerateApi implements MemberApi {
  _GenerateApi(this.place, this.equipment);

  final String place;
  final List<String> equipment;
  Map<String, dynamic>? sent;

  @override
  Future<Map<String, dynamic>> fetchHomeGymProfile() async => {
        'member': {'training_place': place, 'goal': 'stay_fit'},
      };

  @override
  Future<Map<String, dynamic>> fetchHomeGymEquipment({String? place}) async => {
        'equipment': [
          for (final id in equipment) {'id': id, 'selected': true},
        ],
      };

  @override
  Future<Map<String, dynamic>> generateHomeGymPlan(
    Map<String, dynamic> body,
  ) async {
    sent = body;
    return {};
  }

  @override
  Future<Map<String, dynamic>> fetchActivePlan() async => {
        'plan': {'id': 'p1'},
      };

  @override
  Future<Map<String, dynamic>> updateHomeGymRuntime(
    Map<String, dynamic> data,
  ) async =>
      {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  SignupStepId step,
  SignupDraft draft,
) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  draft.stepIndex = draft.steps.indexOf(step);
  SharedPreferences.setMockInitialValues({
    'pocket_signup_draft_v1': jsonEncode(draft.toJson()),
  });
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [catalogRepositoryProvider.overrideWithValue(_OldCatalog())],
  );
  addTearDown(container.dispose);
  container.listen(signupControllerProvider, (_, _) {});
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SignupFlowScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

List<String> _cards(WidgetTester tester) => [
      for (final card in tester
          .widgetList<PocketChoiceCard>(find.byType(PocketChoiceCard)))
        card.title,
    ];

void main() {
  testWidgets('No equipment stays a place but is not a muscle area',
      (tester) async {
    final container =
        await _open(tester, SignupStepId.trainPlace, SignupDraft());
    expect(_cards(tester), ['At a Gym', 'Home with equipment', 'No equipment']);

    await tester.tap(find.text('No equipment'));
    await tester.pumpAndSettle();
    SignupDraft draft() => container.read(signupControllerProvider);
    expect(draft().trainPlace, 'none');

    while (draft().current != SignupStepId.planType) {
      final before = draft().stepIndex;
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(draft().stepIndex, before + 1);
    }
    expect(find.text('Muscle area'), findsWidgets);
    expect(_cards(tester), ['Full Body']);
  });

  testWidgets('gym keeps Full, Upper and Lower Body', (tester) async {
    await _open(tester, SignupStepId.planType, SignupDraft());
    expect(_cards(tester), ['Full Body', 'Upper Body', 'Lower Body']);
  });

  testWidgets('Fat Loss keeps Full Body only', (tester) async {
    await _open(
      tester,
      SignupStepId.planType,
      SignupDraft(goal: 'fat_loss'),
    );
    expect(_cards(tester), ['Full Body']);
  });

  testWidgets('a saved No equipment choice opens as Full Body', (tester) async {
    final container = await _open(
      tester,
      SignupStepId.planType,
      SignupDraft(trainPlace: 'none', planType: 'without_equipment'),
    );
    expect(container.read(signupControllerProvider).planType, 'full_body');
    final card = tester.widget<PocketChoiceCard>(find.byType(PocketChoiceCard));
    expect(card.title, 'Full Body');
    expect(card.selected, isTrue);
  });

  for (final (name, place, equipment, expected) in [
    ('no equipment place', 'none', <String>[], 'without_equipment'),
    (
      'home without strength equipment',
      'home',
      ['cardio__treadmill'],
      'without_equipment',
    ),
    (
      'gym with strength equipment',
      'gym',
      ['barbells_dumbbells__dumbbells'],
      'full_body',
    ),
  ]) {
    test('generate after Full Body: $name', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _GenerateApi(place, equipment);
      final gates = OnboardingStore();
      await gates.setFirstPlanType('1', 'full_body');
      await OnboardingRepository(memberApi: api, gates: gates)
          .completePlanGeneration('1');
      expect(api.sent, {'plan_type': expected});
    });
  }
}
