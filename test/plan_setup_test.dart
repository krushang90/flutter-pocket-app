import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/theme/app_theme.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/equipment/data/equipment_ui_rules.dart';
import 'package:pocket_app/features/equipment/data/home_equipment_catalog.dart';
import 'package:pocket_app/features/equipment/presentation/equipment_group_card.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/onboarding/domain/signup_draft.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_controller.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_flow_screen.dart';
import 'package:pocket_app/features/plan_setup/data/equipment_draft_store.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_flow_screens.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_setup_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _row(
  String id,
  String name,
  String group,
  String slug, {
  bool fixed = false,
}) =>
    {
      'id': id,
      'name': name,
      'home_list': true,
      'gym_fixed': fixed,
      'is_cardio': group == 'cardio',
      'is_accessory': group == 'accessories',
      'equipment_groups': {'code': group},
      'catalog_slug': slug,
    };

/// 10 items; the accessories are the last two.
final _rows = [
  _row('id-01', 'Adjustable Bench', 'benches_bars_rack',
      'benches_bars_rack__adjustable_bench'),
  _row('id-02', 'Flat Bench', 'benches_bars_rack',
      'benches_bars_rack__flat_bench'),
  _row('id-03', 'Pull Up Bar', 'benches_bars_rack',
      'benches_bars_rack__pull_up_bar', fixed: true),
  _row('id-04', 'Lat Pulldown Cable', 'cables', 'cables__lat_pulldown_cable'),
  _row('id-05', 'Rowing Cable', 'cables', 'cables__rowing_cable'),
  _row('id-06', 'Dumbbells', 'barbells_dumbbells',
      'barbells_dumbbells__dumbbells'),
  _row('id-07', 'Leg Extension', 'leg_machines', 'legs__leg_extension'),
  _row('id-08', 'Treadmill', 'cardio', 'cardio__treadmill'),
  _row('id-09', 'Olympic Plate', 'accessories', 'accessories__olympic_plate',
      fixed: true),
  _row('id-10', 'Jump Rope', 'accessories', 'accessories__jump_rope'),
];

const _rules = {
  'group_titles': {
    'benches_bars_rack': 'BENCHES, BARS, RACK',
    'cables': 'CABLES',
    'barbells_dumbbells': 'BARBELLS & DUMBBELLS',
    'cardio': 'CARDIO',
  },
};

const _injuries = [
  'Neck pain / stiff neck',
  'Shoulder pain (rotator cuff, frozen shoulder)',
  'Chest strain',
  'Elbow pain (tennis / golfer\'s)',
  'Wrist pain',
  'Upper back pain',
  'Lower back pain',
  'Abdominal strain',
  'Hip pain',
];

class _FakeCatalog implements CatalogRepository {
  @override
  bool get apiConfigured => true;

  @override
  Future<List<CatalogCategory>> fetchEquipmentCategories() async =>
      equipmentCategoriesFromApiRows(_rows);

  @override
  Future<CatalogOptions> fetchOptions() async => const CatalogOptions(
        planTypes: [
          (value: 'full_body', label: 'Full Body'),
          (value: 'upper_body', label: 'Upper Body'),
          (value: 'lower_body', label: 'Lower Body'),
          (value: 'custom', label: 'Custom'),
        ],
        sessionMinutes: [30, 45, 60, 75, 90],
        levelIntermediateAt: 65,
        levelAdvancedAt: 391,
      );

  @override
  Future<List<CatalogChoice>> fetchGoalOptions() async => const [
        (value: 'fat_loss', label: 'Fat Loss'),
        (value: 'stay_fit', label: 'Stay Fit'),
        (value: 'muscle_building', label: 'Muscle Bldg.'),
      ];

  @override
  Future<List<String>> fetchInjuryLabels() async => _injuries;

  @override
  Future<List<String>> fetchMedicalLabels() async =>
      const ['High blood pressure', 'Diabetes', 'Other'];

  @override
  Future<Map<String, String>> fetchContentMap() async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeApi implements MemberApi {
  @override
  Future<Map<String, dynamic>> fetchMembership() async => {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepo implements PocketMemberRepository {
  _FakeRepo({this.saved = const {}});

  /// Ticked ids by place; `''` is the current list.
  final Map<String, List<String>> saved;
  List<String>? sent;

  @override
  int lastExercisesChanged = 0;

  @override
  Future<Map<String, dynamic>> fetchEquipment({String? place}) async => {
        'equipment': [
          for (final id in saved[place ?? ''] ?? const <String>[])
            {'equipment_item_id': id, 'selected': true},
        ],
      };

  @override
  Future<int> replaceEquipment(
    List<Map<String, dynamic>> rows, {
    String? place,
  }) async {
    sent = [for (final row in rows) '${row['id']}'];
    return 0;
  }

  @override
  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async =>
      {};

  @override
  Future<Map<String, dynamic>> fetchRuntime() async => {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDashboard extends MemberDashboardController {
  _FakeDashboard(this.level, this.days, this.place);

  final String level;
  final int days;
  final String place;

  @override
  Future<MemberDashboard> build() async => MemberDashboard(
        stats: const {},
        runtime: {
          'runtime': {'workout_days_done': days},
        },
        exercises: const [],
        profile: {'training_place': place, 'experience_level': level},
        planDays: const [],
        todayDayIndex: 0,
        streak: 0,
        weekBars: const [],
      );

  @override
  Future<void> refresh() async {}
}

class _FakePrefs extends Final9PrefsController {
  _FakePrefs(this.initial);

  final Final9Prefs initial;
  final patches = <Final9Prefs>[];

  @override
  Final9PrefsUi build() => Final9PrefsUi(prefs: initial, ready: true);

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async {
    patches.add(next);
    state = Final9PrefsUi(prefs: next, ready: true);
  }
}

class _Env {
  _Env(this.container, this.prefs, this.repo);

  final ProviderContainer container;
  final _FakePrefs prefs;
  final _FakeRepo repo;
}

const _gymSaved = {
  '': ['id-01', 'id-06', 'id-10'],
  'gym': ['id-01', 'id-06', 'id-10'],
};

Future<_Env> _pump(
  WidgetTester tester,
  Widget screen, {
  String level = 'beginner',
  int days = 0,
  String place = 'gym',
  Final9Prefs initial = const Final9Prefs(),
  Map<String, List<String>> saved = _gymSaved,
  SignupDraft? draft,
  Size size = const Size(400, 1600),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (draft != null) 'pocket_signup_draft_v1': jsonEncode(draft.toJson()),
  });
  final prefs = _FakePrefs(initial);
  final repo = _FakeRepo(saved: saved);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      catalogRepositoryProvider.overrideWithValue(_FakeCatalog()),
      memberApiProvider.overrideWithValue(_FakeApi()),
      memberDashboardProvider
          .overrideWith(() => _FakeDashboard(level, days, place)),
      final9PrefsProvider.overrideWith(() => prefs),
      pocketMemberRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  container.listen(memberDashboardProvider, (_, _) {});
  container.listen(equipmentDraftProvider, (_, _) {});
  if (draft != null) container.listen(signupControllerProvider, (_, _) {});
  await tester.runAsync(() => container.read(memberDashboardProvider.future));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      for (final path in [
        'help',
        'equipment',
        'health-safety',
        'custom-plans',
        'plan-setup',
      ])
        GoRoute(
          path: '/app/$path',
          builder: (_, _) => Scaffold(body: Text('PAGE $path')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pump();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Env(container, prefs, repo);
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps outside the sheet.
Future<void> _dismiss(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

Finder _rich(String text) => find.text(text, findRichText: true);

SignupDraft _signup(SignupStepId step) {
  final draft = SignupDraft(trainPlace: 'home', equipmentIds: ['id-01']);
  draft.stepIndex = draft.steps.indexOf(step);
  return draft;
}

void main() {
  setUpAll(() async {
    Future<void> load(String family, File file) async {
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      await (FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }

    await load('Outfit', File('assets/fonts/Outfit-Variable.ttf'));
    final flutter = Platform.environment['FLUTTER_ROOT'];
    await load(
      'MaterialIcons',
      File(
        '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
    );
  });

  setUp(() {
    EquipmentUiRegistry.replace(EquipmentUiRules.fromJson(_rules));
    equipmentCategoriesFromApiRows(_rows);
  });
  tearDown(() {
    EquipmentUiRegistry.clear();
    EquipmentCatalogRegistry.clear();
  });

  group('Plan Setup', () {
    for (final (level, days, name, line, ring) in [
      ('beginner', 1, 'Beginner', '1 workout day · Intermediate at 65', '/ 65'),
      ('intermediate', 100, 'Intermediate', '100 workout days · Advanced at 391',
          '/ 391'),
      ('advanced', 400, 'Advanced', '400 workout days', 'DAYS'),
    ]) {
      testWidgets('level card: $name', (tester) async {
        await _pump(tester, const PlanSetupScreen(), level: level, days: days);
        expect(find.text(name), findsOneWidget);
        expect(_rich(line), findsOneWidget);
        expect(find.text('$days'), findsOneWidget);
        expect(find.text(ring), findsOneWidget);
        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(
          bar.value,
          closeTo(level == 'advanced' ? 1 : days / (days == 1 ? 65 : 391), .001),
        );
      });
    }

    testWidgets('rows show live values and open help', (tester) async {
      await _pump(
        tester,
        const PlanSetupScreen(),
        initial: const Final9Prefs(
          injuries: ['Wrist pain'],
          medicalProblems: ['Diabetes'],
        ),
      );
      // Three saved and two locked at a gym, accessories included.
      expect(find.text('At a Gym · 5 items'), findsOneWidget);
      for (final value in [
        'Stay Fit',
        'Full Body',
        'Guided',
        '5 days',
        '60 min',
        '2 ticked',
      ]) {
        expect(find.text(value), findsOneWidget, reason: value);
      }
      expect(find.text('Your Custom plans'), findsNothing);
      await tester.tap(find.byIcon(Icons.question_mark));
      await tester.pumpAndSettle();
      expect(find.text('PAGE help'), findsOneWidget);
    });

    testWidgets('the count matches My Equipment', (tester) async {
      await _pump(tester, const MyEquipmentScreen());
      expect(find.text('5 / 10'), findsOneWidget);
      expect(find.text('Save changes (5 items)'), findsOneWidget);
    });

    testWidgets('each row opens its popup and one tap selects', (tester) async {
      final env = await _pump(tester, const PlanSetupScreen());
      Future<void> pick(String row, String option) async {
        await _tap(tester, row);
        expect(find.byType(CanvasSheetBody), findsOneWidget, reason: row);
        await _tap(tester, option);
      }

      await pick('Goal', 'Muscle Bldg.');
      await pick('Muscle focus', 'Upper Body');
      await pick('Duration', '75 min');
      expect(find.byType(CanvasSheetBody), findsNothing);
      final prefs = env.container.read(final9PrefsProvider).prefs;
      expect(prefs.planType, 'upper_body');
      expect(prefs.sessionMinutes, 75);
      expect(find.text('Muscle Bldg.'), findsOneWidget);

      await _tap(tester, 'Plan type');
      expect(find.text('Custom Plan'), findsOneWidget);
      await _dismiss(tester);
      await _tap(tester, 'Health & safety');
      expect(find.text('PAGE health-safety'), findsOneWidget);
    });

    testWidgets('other days ask for a Custom Plan without moving the page',
        (tester) async {
      await _pump(tester, const PlanSetupScreen(), size: const Size(400, 700));
      await tester.ensureVisible(find.text('Days a week'));
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('Days a week')).dy;
      await tester.tap(find.text('Days a week'));
      await tester.pumpAndSettle();
      await _tap(tester, '4 days');
      expect(find.text('Switch to a Custom Plan?'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Days a week')).dy, before);
      await _tap(tester, 'Keep 5-day');
      expect(find.text('5 days'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Days a week')).dy, before);
    });

    testWidgets('add-ons save their ticks', (tester) async {
      final env = await _pump(tester, const PlanSetupScreen());
      await _tap(tester, 'Add extra time for Cardio');
      expect(env.prefs.patches.last.cardioEnabled, isFalse);
      await _tap(tester, 'Include Pro Workout');
      expect(env.prefs.patches.last.proWorkoutEnabled, isFalse);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('custom members still see their plans', (tester) async {
      await _pump(
        tester,
        const PlanSetupScreen(),
        initial: const Final9Prefs(planType: 'custom'),
      );
      await _tap(tester, 'Your Custom plans');
      expect(find.text('PAGE custom-plans'), findsOneWidget);
    });
  });

  group('Equipment sheet', () {
    EquipmentDraft draftOf(_Env env) =>
        env.container.read(equipmentDraftProvider);

    testWidgets('close and same place change nothing', (tester) async {
      final env = await _pump(tester, const PlanSetupScreen());
      await _tap(tester, 'Equipment');
      expect(find.text('5 items selected · At a Gym'), findsOneWidget);
      await _tap(tester, 'No equipment');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(draftOf(env).dirty, isFalse);

      await _tap(tester, 'Equipment');
      await _tap(tester, 'Apply selection');
      expect(draftOf(env).dirty, isFalse);
      expect(find.byType(CanvasSheetBody), findsNothing);
    });

    testWidgets('No equipment applies and hides the list card', (tester) async {
      final env = await _pump(tester, const PlanSetupScreen());
      await _tap(tester, 'Equipment');
      await _tap(tester, 'No equipment');
      await _tap(tester, 'Apply selection');
      expect(draftOf(env).place, 'none');
      expect(find.text('No equipment'), findsOneWidget);
      await _tap(tester, 'Equipment');
      expect(find.text('Edit equipment list'), findsNothing);
    });

    testWidgets('a saved list still asks first', (tester) async {
      final env = await _pump(
        tester,
        const PlanSetupScreen(),
        saved: {..._gymSaved, 'home': ['id-02', 'id-04', 'id-10']},
      );
      await _tap(tester, 'Equipment');
      await _tap(tester, 'Home with equipment');
      await _tap(tester, 'Apply selection');
      await _tap(tester, 'Use saved list');
      expect(draftOf(env).place, 'home');
      expect(draftOf(env).selectedIds, contains('id-10'));
      expect(find.text('Home with equipment · 3 items'), findsOneWidget);
    });

    testWidgets('edit list opens My Equipment', (tester) async {
      await _pump(tester, const PlanSetupScreen());
      await _tap(tester, 'Equipment');
      await _tap(tester, 'Edit equipment list');
      expect(find.text('PAGE equipment'), findsOneWidget);
    });
  });

  group('Health & Safety', () {
    testWidgets('pick, close, Done and Clear', (tester) async {
      final env = await _pump(tester, const HealthSafetyScreen());
      expect(find.byType(PocketMemberTabs), findsNothing);
      await _tap(tester, 'No injuries');
      expect(find.text('Done'), findsOneWidget);
      await _tap(tester, 'Chest strain');
      expect(find.text('1 picked'), findsOneWidget);
      await _dismiss(tester);
      expect(env.prefs.patches, isEmpty);

      await _tap(tester, 'No injuries');
      await _tap(tester, 'Chest strain');
      await _tap(tester, 'Wrist pain');
      await _tap(tester, 'Done (2)');
      expect(env.prefs.patches.last.injuries, ['Chest strain', 'Wrist pain']);

      await _tap(tester, 'Chest strain, Wrist pain');
      await _tap(tester, 'Clear');
      await _tap(tester, 'Done');
      expect(env.prefs.patches.last.injuries, ['None']);
    });

    testWidgets('a medical problem drops the old consent', (tester) async {
      final env = await _pump(tester, const HealthSafetyScreen());
      await _tap(tester, 'None of these');
      await _tap(tester, 'Diabetes');
      await _tap(tester, 'Done (1)');
      expect(env.prefs.patches.last.medicalProblems, ['Diabetes']);
      expect(env.prefs.patches.last.medicalConsent, isFalse);
      await _tap(tester, 'Diabetes');
      await _tap(tester, 'Clear');
      await _tap(tester, 'Done');
      expect(env.prefs.patches.last.medicalProblems, isEmpty);
    });
  });

  group('My Equipment', () {
    testWidgets('select all, unselect all and the locked item', (tester) async {
      final env = await _pump(tester, const MyEquipmentScreen());
      expect(find.byType(PocketMemberTabs), findsNothing);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.text('Locked at a gym'), findsOneWidget);
      await _tap(tester, 'Select all');
      expect(find.text('3 of 3'), findsOneWidget);
      expect(find.text('6 / 10'), findsOneWidget);
      await _tap(tester, 'Unselect all');
      expect(find.text('1 of 3'), findsOneWidget);
      await _tap(tester, 'Pull Up Bar');
      expect(find.text('4 / 10'), findsOneWidget);
      // The accessory in another group stays ticked.
      expect(
        env.container.read(equipmentDraftProvider).selectedIds,
        contains('id-10'),
      );
    });

    testWidgets('a full group turns green', (tester) async {
      await _pump(tester, const MyEquipmentScreen());
      Color? colorOf(String text) =>
          tester.widget<Text>(find.text(text)).style?.color;
      expect(colorOf('1 of 1'), const Color(0xFF16A34A));
      expect(colorOf('2 of 3'), isNot(const Color(0xFF16A34A)));
    });

    testWidgets('photo opens large and does not tick', (tester) async {
      await _pump(tester, const MyEquipmentScreen());
      await tester.tap(find.byKey(const ValueKey('photo-id-02')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await _dismiss(tester);
      expect(find.text('5 / 10'), findsOneWidget);
    });

    testWidgets('leaving with new ticks asks first', (tester) async {
      final env = await _pump(tester, const MyEquipmentScreen());
      await _tap(tester, 'Flat Bench');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await _tap(tester, 'Keep editing');
      expect(find.text('6 / 10'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, 'Discard');
      expect(env.container.read(equipmentDraftProvider).dirty, isFalse);
      expect(find.text('PAGE plan-setup'), findsOneWidget);
      expect(env.repo.sent, isNull);
    });
  });

  group('signup', () {
    testWidgets('health rows save the same values', (tester) async {
      final env = await _pump(
        tester,
        const SignupFlowScreen(),
        draft: _signup(SignupStepId.injuries),
        size: const Size(400, 2400),
      );
      SignupDraft draft() => env.container.read(signupControllerProvider);
      expect(find.text('Step 11 of 15'), findsOneWidget);
      expect(find.text('ONBOARDING PROGRESS'), findsOneWidget);
      await _tap(tester, 'Wrist pain');
      expect(draft().injuries, ['Wrist pain']);
      await _tap(tester, 'No injuries');
      expect(draft().injuries, isEmpty);
      expect(draft().injuriesNone, isTrue);
      await _tap(tester, 'Diabetes');
      expect(draft().medicalProblems, ['Diabetes']);
      expect(draft().medicalNone, isFalse);
      await _tap(tester, 'None of these');
      expect(draft().medicalProblems, isEmpty);
      expect(draft().medicalNone, isTrue);
    });

    testWidgets('place and session time save the same values', (tester) async {
      var env = await _pump(
        tester,
        const SignupFlowScreen(),
        draft: _signup(SignupStepId.trainPlace),
      );
      await _tap(tester, 'No equipment');
      expect(env.container.read(signupControllerProvider).trainPlace, 'none');

      env = await _pump(
        tester,
        const SignupFlowScreen(),
        draft: _signup(SignupStepId.duration),
      );
      await _tap(tester, '60 min');
      expect(env.container.read(signupControllerProvider).sessionMinutes, 60);
    });
  });

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('fits at $width px, text $scale', (tester) async {
        final size = Size(width, 640);
        Future<void> open(Widget screen, {SignupDraft? draft}) => _pump(
              tester,
              screen,
              draft: draft,
              size: size,
              scale: scale,
              days: 40,
              initial: const Final9Prefs(injuries: ['Wrist pain']),
            );

        await open(const PlanSetupScreen());
        for (final row in [
          'Goal',
          'Muscle focus',
          'Plan type',
          'Days a week',
          'Duration',
        ]) {
          await _tap(tester, row);
          expect(find.byType(CanvasSheetBody), findsOneWidget, reason: row);
          await _dismiss(tester);
        }
        await _tap(tester, 'Equipment');
        await _tap(tester, 'Apply selection');
        expect(find.byType(CanvasSheetBody), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Save changes'),
          200,
          scrollable: find.byType(Scrollable).first,
        );

        await open(const HealthSafetyScreen());
        await _tap(tester, 'Wrist pain');
        await _tap(tester, 'Done (1)');
        expect(find.byType(CanvasSheetBody), findsNothing);

        await open(const MyEquipmentScreen());
        expect(find.byType(EquipmentGroupCard), findsWidgets);
        for (final step in [
          SignupStepId.trainPlace,
          SignupStepId.goal,
          SignupStepId.planType,
          SignupStepId.injuries,
          SignupStepId.duration,
        ]) {
          await open(const SignupFlowScreen(), draft: _signup(step));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Renders for comparing with the mockups; run with --update-goldens.
  testWidgets('render', (tester) async {
    const size = Size(400, 860);
    Future<void> shot(String name) => expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../build/$name.png'),
        );

    await _pump(tester, const PlanSetupScreen(), size: size);
    await shot('setup_main');
    await _tap(tester, 'Equipment');
    await shot('setup_equipment_sheet');
    await _pump(tester, const HealthSafetyScreen(), size: size);
    await _tap(tester, 'No injuries');
    await _tap(tester, _injuries[1]);
    await shot('setup_injuries_sheet');
    await _pump(tester, const MyEquipmentScreen(), size: size);
    await shot('setup_my_equipment');
    await _pump(
      tester,
      const SignupFlowScreen(),
      draft: _signup(SignupStepId.injuries),
      size: size,
    );
    await shot('setup_signup_health');
  }, skip: !autoUpdateGoldenFiles);
}
