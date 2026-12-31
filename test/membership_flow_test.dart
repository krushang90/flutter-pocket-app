import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/app/app.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/core/theme/app_theme.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/equipment/data/home_equipment_catalog.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _refused =
    'This membership is already active. You can upgrade, or renew when 7 days or fewer remain.';

Map<String, dynamic> _plan(String kind, String name, int days, int price) => {
  'code': '${kind}_${name.toLowerCase()}',
  'name': '${kind == 'guided' ? 'Guided' : 'Custom'} $name',
  'duration_days': days,
  'kind': kind,
  'price_inr': price,
};

final _plans = [
  for (final kind in ['guided', 'custom']) ...[
    _plan(kind, 'Monthly', 30, 299),
    _plan(kind, 'Yearly', 365, 2499),
  ],
];

Map<String, dynamic> _design(int days, {bool active = true}) => {
  'area': 'full_body',
  'custom_area': 'full_body',
  'name': 'Full Body',
  'active': active,
  'custom_days': [
    for (var d = 1; d <= days; d++)
      {
        'day_no': d,
        'muscle_codes': [d.isOdd ? 'chest' : 'quads'],
      },
  ],
};

/// Acts like the backend: a payment changes what the next GET returns.
class _FakeApi implements MemberApi {
  _FakeApi({
    this.plan = 'guided_monthly',
    this.trial = false,
    this.canRenew = false,
    this.designs = const [],
  });

  String plan;
  bool trial;
  bool canRenew;
  List<Map<String, dynamic>> designs;
  var failFetch = false;
  Object? checkoutError;
  Object? payError;
  var checkouts = 0;

  bool get _custom => plan.startsWith('custom');

  Map<String, dynamic> get _membership => {
    'plans': _plans,
    'membership': {
      'plan_code': plan,
      'kind': _custom ? 'custom' : 'guided',
      'status': trial ? 'trial' : 'active',
      'is_trial': trial,
      'starts_at': '2026-12-01',
      'expires_at': '2099-01-01',
      'auto_renew': true,
    },
    'invoices': const [],
    'days_left': 20,
    'can_renew': canRenew,
    'can_upgrade_to_custom': !_custom,
    'needs_custom_setup':
        _custom && !trial && !designs.any((d) => d['active'] == true),
  };

  @override
  Future<Map<String, dynamic>> fetchMembership() async {
    if (failFetch) throw ApiFailure('Could not reach Pocket.', endpoint: '');
    return _membership;
  }

  @override
  Future<Map<String, dynamic>> checkoutMembership({
    required String planCode,
    required String method,
    String? offerCode,
  }) async {
    checkouts++;
    if (checkoutError case final error?) throw error;
    return {
      'sandbox': true,
      'payment': {'id': planCode, 'amount_inr': 299},
    };
  }

  @override
  Future<Map<String, dynamic>> payMembership({
    required String paymentId,
    bool sandbox = false,
  }) async {
    if (payError case final error?) throw error;
    plan = paymentId;
    trial = false;
    return {
      ..._membership,
      'invoice': {'invoice_no': 'PG-1', 'amount_inr': 299, 'gst_inr': 45},
    };
  }

  @override
  Future<Map<String, dynamic>> fetchCustomPlans() async => {'items': designs};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRepo implements PocketMemberRepository {
  _FakeRepo(this.memberApi);

  @override
  final MemberApi memberApi;

  @override
  int lastExercisesChanged = 0;

  @override
  Future<Map<String, dynamic>?> loadActiveCustomPlan() async => null;

  @override
  Future<Map<String, dynamic>?> loadCustomPlanForArea(String area) async =>
      (memberApi as _FakeApi).designs.firstOrNull;

  @override
  Future<Map<String, dynamic>> fetchNotifications() async => {
    'items': const [],
  };

  @override
  Future<Map<String, dynamic>> fetchEquipment({String? place}) async => {
    'equipment': const [],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCatalog implements CatalogRepository {
  @override
  bool get apiConfigured => true;

  @override
  Future<List<CatalogCategory>> fetchEquipmentCategories() async => const [];

  @override
  Future<CatalogOptions> fetchOptions() async => const CatalogOptions(
    planTypes: [(value: 'full_body', label: 'Full Body')],
    sessionMinutes: [30, 45, 60, 75, 90],
  );

  @override
  Future<List<CatalogChoice>> fetchGoalOptions() async => const [
    (value: 'stay_fit', label: 'Stay Fit'),
  ];

  @override
  Future<Map<String, String>> fetchContentMap() async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.authenticated);
}

class _FakeDashboard extends MemberDashboardController {
  @override
  Future<MemberDashboard> build() async => const MemberDashboard(
    stats: {},
    runtime: {},
    exercises: [],
    profile: {'id': 'm1', 'training_place': 'gym'},
    planDays: [],
    todayDayIndex: 0,
    streak: 0,
    weekBars: [],
    hasActivePlan: true,
  );

  @override
  Future<void> refresh() async {}
}

class _FakePrefs extends Final9PrefsController {
  @override
  Final9PrefsUi build() =>
      const Final9PrefsUi(prefs: Final9Prefs(), ready: true);

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async => state = Final9PrefsUi(prefs: next, ready: true);
}

class _FakeUi extends PocketUiController {
  @override
  PocketUiState build() => const PocketUiState();
}

class _FakeSession extends WorkoutSessionController {
  @override
  WorkoutSessionUi build() => const WorkoutSessionUi();

  @override
  Future<void> bootstrap() async {}
}

/// The app's own router, so the query parameters are tested too.
Future<GoRouter> _pump(
  WidgetTester tester,
  _FakeApi api, {
  String? at,
  Size size = const Size(400, 1600),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      memberApiProvider.overrideWithValue(api),
      pocketMemberRepositoryProvider.overrideWithValue(_FakeRepo(api)),
      catalogRepositoryProvider.overrideWithValue(_FakeCatalog()),
      authControllerProvider.overrideWith(_FakeAuth.new),
      memberDashboardProvider.overrideWith(_FakeDashboard.new),
      final9PrefsProvider.overrideWith(_FakePrefs.new),
      pocketUiProvider.overrideWith(_FakeUi.new),
      workoutSessionProvider.overrideWith(_FakeSession.new),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(routerProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (at != null) {
    router.go(at);
    await tester.pumpAndSettle();
  }
  return router;
}

String _path(GoRouter router) => router.state.uri.path;

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _headerBack(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(PocketNavHeader),
      matching: find.byIcon(Icons.chevron_left),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// From Change plan to the end of a payment.
Future<void> _payNow(WidgetTester tester) async {
  await _tap(tester, 'Continue to pay');
  await _tap(tester, 'Continue');
  await _tap(tester, 'Pay');
}

/// Lets the top notice close.
Future<void> _settleNotice(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

Future<void> _askCustom(WidgetTester tester) async {
  await _tap(tester, 'Plan type');
  await _tap(tester, 'Custom Plan');
}

Future<void> _askDays(WidgetTester tester, int days) async {
  await _tap(tester, 'Days a week');
  await _tap(tester, '$days days');
  await _tap(tester, 'Create my Custom Plan');
}

void main() {
  setUpAll(() async {
    final font = await File('assets/fonts/Outfit-Variable.ttf').readAsBytes();
    await (FontLoader('Outfit')
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load();
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('pocket/notifications'),
          (call) async => call.method == 'areEnabled' ? true : null,
        );
  });

  group('leaving', () {
    for (final page in [
      'membership',
      'membership-trial',
      'membership-change',
      'membership-pay',
      'membership-done',
      'membership-autorenew',
      'plan-ended',
    ]) {
      testWidgets('$page goes Home when nothing is under it', (tester) async {
        final router = await _pump(tester, _FakeApi(), at: '/app/$page');
        expect(_path(router), '/app/$page');
        await _headerBack(tester);
        expect(_path(router), '/app/home');

        router.go('/app/$page');
        await tester.pumpAndSettle();
        await _systemBack(tester);
        expect(_path(router), '/app/home');

        if (page == 'plan-ended') return;
        router.go('/app/$page');
        await tester.pumpAndSettle();
        await _tap(tester, 'Back to Home');
        expect(_path(router), '/app/home');
      });

      testWidgets('$page returns to the page under it', (tester) async {
        final router = await _pump(tester, _FakeApi(), at: '/app/settings');
        for (final back in [_headerBack, _systemBack]) {
          router.push('/app/$page');
          await tester.pumpAndSettle();
          expect(_path(router), '/app/$page');
          await back(tester);
          expect(_path(router), '/app/settings');
        }
      });
    }
  });

  group('after a Custom payment', () {
    testWidgets('Plan Setup Custom opens Custom setup', (tester) async {
      final api = _FakeApi();
      final router = await _pump(tester, api, at: '/app/plan-setup');
      await _askCustom(tester);
      await _tap(tester, 'Upgrade to Custom');
      expect(_path(router), '/app/membership-change');
      await _payNow(tester);
      expect(_path(router), '/app/custom-setup');
      expect(api.plan, 'custom_yearly');
      await _headerBack(tester);
      expect(_path(router), '/app/plan-setup');
      expect(find.text('Set up Custom Plan'), findsOneWidget);
      await _settleNotice(tester);
    });

    testWidgets('Plan Setup Custom opens saved designs', (tester) async {
      final api = _FakeApi(designs: [_design(4, active: false)]);
      final router = await _pump(tester, api, at: '/app/plan-setup');
      await _askCustom(tester);
      await _tap(tester, 'Upgrade to Custom');
      await _payNow(tester);
      expect(_path(router), '/app/custom-plans');
      await _settleNotice(tester);
    });

    for (final days in [3, 4, 6, 7]) {
      testWidgets('$days days opens setup with $days days', (tester) async {
        // The saved 5-day design must not replace the chosen number.
        final api = _FakeApi(designs: [_design(5, active: false)]);
        final router = await _pump(tester, api, at: '/app/plan-setup');
        await _askDays(tester, days);
        await _payNow(tester);
        expect(_path(router), '/app/custom-setup');
        final list = find.byType(ListView).last;
        await tester.drag(list, const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(find.text('On Day $days'), findsOneWidget);
        expect(find.text('On Day ${days + 1}'), findsNothing);
        await _settleNotice(tester);
      });
    }

    testWidgets('Use continues', (tester) async {
      final api = _FakeApi(designs: [_design(3)]);
      final router = await _pump(tester, api, at: '/app/custom-plans');
      await _tap(tester, 'Use');
      expect(_path(router), '/app/membership-change');
      await _payNow(tester);
      expect(_path(router), '/app/replace-consent');
      await _settleNotice(tester);
    });

    testWidgets('from Membership, Payment done offers setup', (tester) async {
      final router = await _pump(tester, _FakeApi(), at: '/app/membership');
      await _tap(tester, 'Change plan');
      await _tap(tester, 'Custom Plan');
      await _payNow(tester);
      expect(_path(router), '/app/membership-done');
      await _tap(tester, 'Set up Custom Plan');
      expect(_path(router), '/app/custom-setup');
      await _headerBack(tester);
      expect(_path(router), '/app/membership-done');
      await _tap(tester, 'Back to membership');
      expect(find.text('Set up Custom Plan'), findsOneWidget);
      await _systemBack(tester);
      expect(_path(router), '/app/home');
    });

    testWidgets('paying for Guided instead shows Payment done', (tester) async {
      final api = _FakeApi(trial: true);
      final router = await _pump(tester, api, at: '/app/plan-setup');
      await _askDays(tester, 4);
      await _tap(tester, 'Guided Plan');
      await _payNow(tester);
      expect(_path(router), '/app/membership-done');
      expect(find.text('Set up Custom Plan'), findsNothing);
    });
  });

  group('Custom already active never opens payment', () {
    testWidgets('Plan Setup Custom', (tester) async {
      final api = _FakeApi(plan: 'custom_monthly');
      final router = await _pump(tester, api, at: '/app/plan-setup');
      await _askCustom(tester);
      expect(_path(router), '/app/custom-setup');
      expect(api.checkouts, 0);
    });

    testWidgets('day switch', (tester) async {
      final api = _FakeApi(plan: 'custom_monthly');
      final router = await _pump(tester, api, at: '/app/plan-setup');
      await _askDays(tester, 6);
      expect(_path(router), '/app/custom-setup');
    });

    testWidgets('Use', (tester) async {
      final api = _FakeApi(plan: 'custom_monthly', designs: [_design(3)]);
      final router = await _pump(tester, api, at: '/app/custom-plans');
      await _tap(tester, 'Use');
      expect(_path(router), '/app/replace-consent');
    });
  });

  testWidgets('leaving payment keeps 5 days and Guided', (tester) async {
    final router = await _pump(tester, _FakeApi(), at: '/app/plan-setup');
    await _askDays(tester, 4);
    await _tap(tester, 'Continue to pay');
    expect(_path(router), '/app/membership-pay');
    await _headerBack(tester);
    await _systemBack(tester);
    expect(_path(router), '/app/plan-setup');
    expect(find.text('5 days'), findsOneWidget);
    expect(find.text('Guided'), findsOneWidget);
  });

  testWidgets('a failed check opens nothing and says why', (tester) async {
    final api = _FakeApi()..failFetch = true;
    final router = await _pump(tester, api, at: '/app/plan-setup');
    await _tap(tester, 'Days a week');
    await _tap(tester, '4 days');
    final create = find.text('Create my Custom Plan').last;
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    // The notice closes by itself, so do not settle after this tap.
    await tester.tap(create);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Could not reach Pocket.'), findsOneWidget);
    expect(_path(router), '/app/plan-setup');
    await _settleNotice(tester);
  });

  testWidgets('400 from checkout and pay shows the backend text', (
    tester,
  ) async {
    final api = _FakeApi()
      ..checkoutError = ApiFailure(_refused, endpoint: '', statusCode: 400);
    final router = await _pump(
      tester,
      api,
      at: '/app/membership-pay?plan=guided_monthly',
    );
    await _tap(tester, 'Continue');
    expect(find.text(_refused), findsOneWidget);

    api
      ..checkoutError = null
      ..payError = ApiFailure(_refused, endpoint: '', statusCode: 400);
    await _tap(tester, 'Continue');
    expect(find.text(_refused), findsNothing);
    await _tap(tester, 'Pay');
    expect(find.text(_refused), findsOneWidget);
    expect(find.text('Pay'), findsNothing);

    api.payError = null;
    await _tap(tester, 'Continue');
    expect(api.checkouts, 3);
    await _tap(tester, 'Pay');
    expect(_path(router), '/app/membership-done');
  });

  group('Membership buttons', () {
    for (final (name, api, renew, change) in [
      ('live Guided', () => _FakeApi(), false, true),
      ('renew window', () => _FakeApi(canRenew: true), true, true),
      ('longest Custom', () => _FakeApi(plan: 'custom_yearly'), false, false),
    ]) {
      testWidgets(name, (tester) async {
        await _pump(tester, api(), at: '/app/membership');
        expect(find.text('Renew'), renew ? findsOneWidget : findsNothing);
        expect(
          find.text('Change plan'),
          change ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('after a restart', () {
    for (final page in ['membership', 'plan-setup', 'custom-plans']) {
      testWidgets('$page offers Custom setup', (tester) async {
        final api = _FakeApi(plan: 'custom_monthly');
        final router = await _pump(tester, api, at: '/app/$page');
        await _tap(tester, 'Set up Custom Plan');
        expect(_path(router), '/app/custom-setup');
        // Designed meanwhile: the card goes away.
        api.designs = [_design(3)];
        await _headerBack(tester);
        expect(_path(router), '/app/$page');
        expect(
          find.text('Your Custom membership is active'),
          findsNothing,
        );
      });
    }

    testWidgets('Guided members do not see it', (tester) async {
      await _pump(tester, _FakeApi(), at: '/app/plan-setup');
      expect(find.text('Set up Custom Plan'), findsNothing);
    });
  });

  for (final page in ['membership', 'membership-trial', 'membership-pay']) {
    testWidgets('$page fits a 320 px phone at text 1.5', (tester) async {
      await _pump(
        tester,
        _FakeApi(plan: 'custom_monthly', canRenew: true),
        at: '/app/$page',
        size: const Size(320, 640),
        scale: 1.5,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Payment done fits a 320 px phone', (tester) async {
    final router = await _pump(
      tester,
      _FakeApi(),
      size: const Size(320, 640),
      scale: 1.5,
    );
    // Home itself is not under test here.
    tester.takeException();
    final api = _FakeApi();
    router.go(
      '/app/membership-done',
      extra: await api.payMembership(paymentId: 'custom_monthly'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set up Custom Plan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
