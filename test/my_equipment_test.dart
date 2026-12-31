import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/features/auth/data/auth_repository.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/equipment/data/equipment_ui_rules.dart';
import 'package:pocket_app/features/equipment/data/home_equipment_catalog.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/onboarding/data/onboarding_repository.dart';
import 'package:pocket_app/features/onboarding/domain/signup_draft.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_controller.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_flow_screen.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_flow_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Same shape and flags as `GET /catalog/equipment-ui`. Ids carry no category,
/// because the live ones are UUIDs.
Map<String, dynamic> _row(
  String id,
  String name,
  String group,
  String slug, {
  bool home = false,
  bool fixed = false,
  bool atGym = true,
}) =>
    {
      'id': id,
      'name': name,
      'home_list': home,
      'at_gym': atGym,
      'gym_fixed': fixed,
      'is_cardio': group == 'cardio',
      'is_accessory': group == 'accessories',
      'equipment_groups': {'code': group},
      'catalog_slug': slug,
    };

final _rows = [
  _row('id-01', 'Adjustable Bench', 'benches_bars_rack',
      'benches_bars_rack__adjustable_bench', home: true),
  _row('id-02', 'Flat Bench', 'benches_bars_rack',
      'benches_bars_rack__flat_bench', home: true),
  _row('id-03', 'Pull Up Bar', 'benches_bars_rack',
      'benches_bars_rack__pull_up_bar', fixed: true),
  _row('id-04', 'Scott Bench', 'benches_bars_rack',
      'benches_bars_rack__scott_bench'),
  _row('id-05', 'Seated Bench', 'benches_bars_rack',
      'benches_bars_rack__seated_bench', home: true),
  _row('id-06', 'Adjustable Cable Station', 'cables',
      'cables__adjustable_cable_station', home: true),
  _row('id-07', 'Lat Pulldown Cable', 'cables', 'cables__lat_pulldown_cable',
      home: true),
  _row('id-08', 'Dumbbells', 'barbells_dumbbells',
      'barbells_dumbbells__dumbbells', home: true),
  _row('id-09', 'Kettlebells', 'barbells_dumbbells',
      'barbells_dumbbells__kettlebells', home: true),
  _row('id-10', 'Lying Leg Curl Machine', 'leg_machines',
      'legs__lying_leg_curl_machine', home: true),
  _row('id-11', 'Seated leg Curl Machine', 'leg_machines',
      'legs__seated_leg_curl_machine', home: true),
  _row('id-12', 'Seated leg Extension', 'leg_machines',
      'legs__seated_leg_extension', home: true),
  _row('id-13', 'Pec Deck Machine', 'shoulders_machines',
      'shoulders__pec_deck_machine'),
  _row('id-14', 'Treadmill', 'cardio', 'cardio__treadmill'),
  _row('id-15', 'Olympic Plate', 'accessories', 'accessories__olympic_plate',
      home: true, fixed: true),
  _row('id-16', 'Jump Rope', 'accessories', 'accessories__jump_rope',
      home: true),
  _row('id-17', 'Ab Wheel', 'accessories', 'accessories__ab_wheel'),
  _row('id-18', 'TRX', 'accessories', 'accessories__trx', atGym: false),
];

const _rules = {
  'canvas_home_equipment_ids': [
    'benches_bars_rack__flat_bench',
    'benches_bars_rack__adjustable_bench',
    'benches_bars_rack__seated_bench',
    'cables__lat_pulldown_cable',
    'cables__adjustable_cable_station',
    'legs__leg_extension',
  ],
  'canvas_gym_bench_ids': [
    'benches_bars_rack__flat_bench',
    'benches_bars_rack__pull_up_bar',
  ],
  'canvas_gym_cable_ids': ['cables__lat_pulldown_cable'],
  'canvas_gym_accessory_ids': ['accessories__ab_wheel'],
  'canvas_machine_category_ids': ['shoulders', 'legs'],
  'canvas_machine_usual_counts': {'shoulders': 1, 'legs': 1},
  'group_titles': {
    'benches_bars_rack': 'BENCHES, BARS, RACK',
    'cables': 'CABLES',
    'barbells_dumbbells': 'BARBELLS AND DUMBBELLS',
  },
};

class _FakeCatalog implements CatalogRepository {
  @override
  bool get apiConfigured => true;

  @override
  Future<List<CatalogCategory>> fetchEquipmentCategories() async =>
      equipmentCategoriesFromApiRows(_rows);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepo implements PocketMemberRepository {
  _FakeRepo(this.saved);

  final List<String> saved;
  List<String>? sent;
  Map<String, dynamic>? runtime;

  @override
  Future<Map<String, dynamic>> updateRuntime(Map<String, dynamic> data) async =>
      runtime = data;

  @override
  int lastExercisesChanged = 0;

  @override
  Future<Map<String, dynamic>> fetchEquipment({String? place}) async => {
        'equipment': [
          for (final id in saved) {'equipment_item_id': id, 'selected': true},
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

class _FakeAuth extends AuthController {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.needsSignup, phone: '9000000000');
}

class _FakeUi extends PocketUiController {
  @override
  PocketUiState build() => const PocketUiState();

  @override
  Future<void> patch(PocketUiState next) async {}
}

class _FakeAuthRepo implements AuthRepository {
  @override
  Future<bool> isMockSession() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOnboarding implements OnboardingRepository {
  @override
  Future<void> submitHomeOnboarding(HomeOnboardingPayload payload) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDashboard extends MemberDashboardController {
  @override
  Future<MemberDashboard> build() async => const MemberDashboard(
        stats: {},
        runtime: {},
        exercises: [],
        profile: {'training_place': 'home'},
        planDays: [],
        todayDayIndex: 0,
        streak: 0,
        weekBars: [],
      );

  @override
  Future<void> refresh() async {}
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget screen, {
  SignupDraft? draft,
  _FakeRepo? repo,
  Size size = const Size(400, 2400),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (draft != null) 'pocket_signup_draft_v1': jsonEncode(draft.toJson()),
  });
  final container = ProviderContainer(
    overrides: [
      catalogRepositoryProvider.overrideWithValue(_FakeCatalog()),
      memberDashboardProvider.overrideWith(_FakeDashboard.new),
      if (repo != null) pocketMemberRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  container.listen(memberDashboardProvider, (_, _) {});
  container.listen(signupControllerProvider, (_, _) {});
  await tester.runAsync(() => container.read(memberDashboardProvider.future));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(
        path: '/app/plan-setup',
        builder: (_, _) => const Scaffold(body: Text('PLAN SETUP')),
      ),
      GoRoute(
        path: '/app/exercises-changed',
        builder: (_, _) => const Scaffold(body: Text('CHANGED')),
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
        theme: ThemeData(fontFamily: 'Outfit'),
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
  return container;
}

SignupDraft _draft(String place, [List<String> ids = const []]) {
  final draft = SignupDraft(trainPlace: place, equipmentIds: [...ids]);
  draft.stepIndex = draft.steps.indexOf(SignupStepId.equipment);
  return draft;
}

Finder _footer(String count) =>
    find.text('Selected: $count', findRichText: true);

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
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

  testWidgets('home lists every category, home items first', (tester) async {
    await _pump(tester, const SignupFlowScreen(), draft: _draft('home'));
    expect(find.text('17 items'), findsOneWidget);
    expect(find.text('SHOULDERS'), findsOneWidget);
    expect(find.text('ACCESSORIES'), findsOneWidget);
    for (final name in [
      'Flat Bench',
      'Dumbbells',
      'Kettlebells',
      'Lying Leg Curl Machine',
      'Seated leg Curl Machine',
      'Seated leg Extension',
      'Olympic Plate',
      'Jump Rope',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    // Cardio has its own step; the rest is behind "+ N more" or closed.
    for (final hidden in ['Treadmill', 'Scott Bench', 'TRX', 'Pec Deck Machine']) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    expect(find.textContaining('Add more'), findsNothing);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    // Mockup order, not the catalog's alphabetical one.
    expect(top('Flat Bench'), lessThan(top('Adjustable Bench')));
    expect(top('Seated leg Extension'), lessThan(top('ACCESSORIES')));

    await tester.tap(find.text('+ 2 more, unticked ›').first);
    await tester.pumpAndSettle();
    expect(top('Seated Bench'), lessThan(top('Scott Bench')));
    await _tap(tester, '+ 2 more, unticked ›');
    expect(find.text('TRX'), findsOneWidget);
    await _tap(tester, 'SHOULDERS');
    expect(find.text('Pec Deck Machine'), findsOneWidget);
  });

  testWidgets('home accessories tick, count and clear', (tester) async {
    final container =
        await _pump(tester, const SignupFlowScreen(), draft: _draft('home'));
    List<String> ids() => container.read(signupControllerProvider).equipmentIds;
    expect(ids(), isEmpty);
    // Olympic Plate is locked at a gym only.
    await _tap(tester, 'Olympic Plate');
    await _tap(tester, 'Jump Rope');
    expect(ids(), ['id-15', 'id-16']);
    expect(find.text('2 added'), findsOneWidget);
    expect(find.text('2 of 4'), findsOneWidget);
    await _tap(tester, 'Clear all');
    expect(ids(), isEmpty);
  });

  testWidgets('signup saves the ticked accessories', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = _FakeRepo([]);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuth.new),
        authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
        onboardingRepositoryProvider.overrideWithValue(_FakeOnboarding()),
        pocketMemberRepositoryProvider.overrideWithValue(repo),
        pocketUiProvider.overrideWith(_FakeUi.new),
        memberDashboardProvider.overrideWith(_FakeDashboard.new),
      ],
    );
    addTearDown(container.dispose);
    final ok = await tester.runAsync(
      () => container
          .read(authControllerProvider.notifier)
          .finishSignup(_draft('home', ['id-02', 'id-16', 'id-18'])),
    );
    expect(container.read(authControllerProvider).error, isNull);
    expect(ok, isTrue);
    expect(repo.sent, unorderedEquals(['id-02', 'id-16', 'id-18']));
    expect(repo.runtime?['equipment_ids'], ['id-02', 'id-16', 'id-18']);
  });

  testWidgets('home ticks update every count and Clear all resets', (tester) async {
    final container =
        await _pump(tester, const SignupFlowScreen(), draft: _draft('home'));
    expect(find.text('0 added'), findsOneWidget);

    await _tap(tester, 'Flat Bench');
    expect(_footer('1 equipment item'), findsOneWidget);
    await _tap(tester, 'Adjustable Bench');
    expect(find.text('2 added'), findsOneWidget);
    expect(find.text('2/17'), findsOneWidget);
    expect(find.text('2 of 5'), findsOneWidget);
    expect(find.text('Selected'), findsNWidgets(2));
    expect(_footer('2 equipment items'), findsOneWidget);

    await _tap(tester, 'Clear all');
    expect(find.text('0 added'), findsOneWidget);
    expect(find.text('0/17'), findsOneWidget);
    expect(container.read(signupControllerProvider).equipmentIds, isEmpty);

    await _tap(tester, 'CABLES');
    expect(find.text('Lat Pulldown Cable'), findsNothing);
  });

  testWidgets('gym keeps locked items and opens machine groups', (tester) async {
    final container =
        await _pump(tester, const SignupFlowScreen(), draft: _draft('gym'));
    container.read(signupControllerProvider.notifier).applyPlace('gym');
    await tester.pumpAndSettle();
    List<String> ids() => container.read(signupControllerProvider).equipmentIds;
    // No accessory is ticked for the member; the plate is locked instead.
    for (final id in ['id-15', 'id-16', 'id-17', 'id-18']) {
      expect(ids(), isNot(contains(id)));
    }
    expect(find.text('Locked at a gym'), findsNWidgets(2));
    expect(find.text('Ab Wheel'), findsOneWidget);
    expect(find.text('TRX'), findsNothing);
    expect(find.text('Pec Deck Machine'), findsNothing);

    await _tap(tester, '+ 3 more, unticked ›');
    expect(find.text('Scott Bench'), findsOneWidget);

    await _tap(tester, 'Clear all');
    expect(ids(), ['id-03']);
    await _tap(tester, 'Pull Up Bar');
    await _tap(tester, 'Olympic Plate');
    expect(find.text('2 added'), findsOneWidget);

    await _tap(tester, 'SHOULDERS');
    await _tap(tester, 'Pec Deck Machine');
    expect(ids(), contains('id-13'));

    // The save adds only the gym-fixed accessory.
    final saved = selectionToEquipmentRows(ids()).map((r) => r.name);
    expect(saved, containsAll(['Pull Up Bar', 'Olympic Plate']));
    expect(saved, isNot(contains('Ab Wheel')));
  });

  testWidgets('Plan Setup shows, removes and saves accessories', (tester) async {
    final repo = _FakeRepo(['id-02', 'id-16']);
    await _pump(tester, const MyEquipmentScreen(), repo: repo);
    expect(find.text('BENCHES, BARS, RACK'), findsOneWidget);
    expect(find.text('2 / 18'), findsOneWidget);

    await _tap(tester, 'ACCESSORIES');
    await _tap(tester, 'Jump Rope');
    await _tap(tester, 'TRX');
    await _tap(tester, 'Save changes (2 items)');
    expect(repo.sent, unorderedEquals(['id-02', 'id-18']));
    expect(find.text('CHANGED'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  test('accessories alone are not strength equipment', () {
    expect(equipmentListHasStrength(['id-16', 'id-14']), isFalse);
    expect(equipmentListHasStrength(['id-16', 'id-02']), isTrue);
  });

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.5]) {
      for (final place in ['home', 'gym']) {
        testWidgets('$place fits at $width px, text $scale', (tester) async {
          await _pump(
            tester,
            const SignupFlowScreen(),
            draft: _draft(place, ['id-01', 'id-02', 'id-13']),
            size: Size(width, 3600),
            scale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('My Equipment'), findsOneWidget);
          expect(find.text('Next'), findsOneWidget);
        });
      }
    }
  }

  // Renders for comparing with the mockup; run with --update-goldens.
  testWidgets('render', (tester) async {
    await _pump(
      tester,
      const SignupFlowScreen(),
      draft: _draft('home', ['id-01', 'id-02']),
      size: const Size(418, 1900),
    );
    await expectLater(
      find.byType(SignupFlowScreen),
      matchesGoldenFile('../build/equipment_home.png'),
    );
    await _pump(
      tester,
      const SignupFlowScreen(),
      draft: _draft('gym', ['id-02', 'id-16']),
      size: const Size(418, 1900),
    );
    await expectLater(
      find.byType(SignupFlowScreen),
      matchesGoldenFile('../build/equipment_gym.png'),
    );
  }, skip: !autoUpdateGoldenFiles);
}
