import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/features/settings/domain/membership_pricing.dart';
import 'package:pocket_app/features/settings/presentation/membership_screen.dart';

Map<String, dynamic> _plan(String kind, String duration, int days, int price) => {
      'code': '${kind}_${duration.toLowerCase().replaceAll('-', '_')}',
      'name': '${kind == 'guided' ? 'Guided' : 'Custom'} $duration',
      'duration_days': days,
      'kind': kind,
      'price_inr': price,
    };

final _plans = [
  _plan('guided', 'Monthly', 30, 299),
  _plan('guided', 'Quarterly', 90, 799),
  _plan('guided', 'Half-yearly', 182, 1499),
  _plan('guided', 'Yearly', 365, 2499),
  _plan('custom', 'Monthly', 30, 499),
  _plan('custom', 'Quarterly', 90, 1299),
  _plan('custom', 'Half-yearly', 182, 2399),
  _plan('custom', 'Yearly', 365, 3999),
];

const _trial = {
  'plan_code': 'guided_monthly',
  'kind': 'guided',
  'status': 'trial',
  'is_trial': true,
  'expires_at': '2099-01-01',
};
const _paid = {
  'plan_code': 'guided_quarterly',
  'kind': 'guided',
  'status': 'active',
  'is_trial': false,
  'expires_at': '2099-01-01',
};

Map<String, dynamic> _data(
  Map<String, dynamic>? membership, {
  bool canRenew = false,
}) =>
    {
      'plans': _plans,
      'membership': membership,
      'can_renew': canRenew,
      'can_upgrade_to_custom':
          membership != null && membership['kind'] != 'custom',
    };

class _FakeApi implements MemberApi {
  _FakeApi(this.membership, {this.canRenew = false});

  final Map<String, dynamic>? membership;
  final bool canRenew;
  final offers = <String>[];
  var failLoads = 0;
  Completer<void>? hold;

  @override
  Future<Map<String, dynamic>> fetchMembership() async {
    if (failLoads-- > 0) throw Exception('offline');
    return _data(membership, canRenew: canRenew);
  }

  @override
  Future<Map<String, dynamic>> applyMembershipOffer({
    required String code,
    required String planCode,
    required String intent,
  }) async {
    offers.add('$code $planCode $intent');
    await hold?.future;
    final plan = _plans.firstWhere((p) => p['code'] == planCode);
    return {'amount_inr': (plan['price_inr'] as int) * 90 / 100};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<List<Uri>> _pump(
  WidgetTester tester,
  _FakeApi api, {
  bool custom = false,
  Size size = const Size(400, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <Uri>[];
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            MembershipChangeScreen(preferCustom: custom),
      ),
      GoRoute(
        path: '/app/membership-pay',
        builder: (_, state) {
          opened.add(state.uri);
          return const Scaffold(body: Text('PAY'));
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [memberApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Outfit'),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

Finder _selected(String name) =>
    find.textContaining('Selected: $name', findRichText: true);
Finder _total(String amount) =>
    find.textContaining('$amount incl. GST', findRichText: true);

Future<void> _apply(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextField), code);
  await tester.tap(find.text('Apply'));
  await tester.pumpAndSettle();
}

void main() {
  // The default test font is much wider than the app font.
  setUpAll(() async {
    final outfit = await File('assets/fonts/Outfit-Variable.ttf').readAsBytes();
    await (FontLoader('Outfit')
          ..addFont(Future.value(ByteData.sublistView(outfit))))
        .load();
    final flutter = Platform.environment['FLUTTER_ROOT'];
    final icons = File(
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (flutter != null && icons.existsSync()) {
      final bytes = await icons.readAsBytes();
      await (FontLoader('MaterialIcons')
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }
  });
  test('savings come from the monthly price of the same kind', () {
    final plans = _plans.map(MembershipPlanOption.fromMap).toList();
    expect(
      [
        for (final p in plans)
          (p.code, p.perMonth, p.fullPrice(plans), p.savePercent(plans)),
      ],
      [
        ('guided_monthly', null, null, 0),
        ('guided_quarterly', 266, 897, 11),
        ('guided_half_yearly', 250, 1794, 16),
        ('guided_yearly', 208, 3588, 30),
        ('custom_monthly', null, null, 0),
        ('custom_quarterly', 433, 1497, 13),
        ('custom_half_yearly', 400, 2994, 20),
        ('custom_yearly', 333, 5988, 33),
      ],
    );
    final yearlyOnly = plans.where((p) => p.code == 'guided_yearly').toList();
    expect(yearlyOnly.single.fullPrice(yearlyOnly), isNull);
    expect(yearlyOnly.single.savePercent(yearlyOnly), 0);
  });

  test('rupees use Indian grouping', () {
    expect(formatInr(299), '₹299');
    expect(formatInr(2499), '₹2,499');
    expect(formatInr(2249.1), '₹2,249.10');
    expect(formatInr(1234567), '₹12,34,567');
  });

  testWidgets('trial starts on Yearly and the switch keeps the duration',
      (tester) async {
    await _pump(tester, _FakeApi(_trial));
    expect(_selected('Guided Yearly'), findsOneWidget);
    expect(_total('₹2,499'), findsOneWidget);
    expect(find.text('BEST VALUE · SAVE 30%'), findsOneWidget);
    expect(find.text('₹3,588'), findsOneWidget);
    expect(find.text('Save 16%'), findsOneWidget);
    expect(find.text('Save 11%'), findsOneWidget);
    expect(find.text('30 days · Flexible'), findsOneWidget);

    await tester.tap(find.text('Quarterly'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom Plan'));
    await tester.pumpAndSettle();
    expect(_selected('Custom Quarterly'), findsOneWidget);
    expect(find.text('Custom prices'), findsOneWidget);
    expect(find.text('BEST VALUE · SAVE 33%'), findsOneWidget);
  });

  testWidgets('first selection follows the member', (tester) async {
    await _pump(tester, _FakeApi(_paid, canRenew: true));
    expect(_selected('Guided Quarterly'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _FakeApi(_paid));
    expect(_selected('Guided Yearly'), findsOneWidget);
    expect(find.text('Quarterly'), findsNothing);
    expect(find.text('Monthly'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      _FakeApi({..._paid, 'status': 'ended'}, canRenew: true),
    );
    expect(_selected('Guided Yearly'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _FakeApi(null));
    expect(_selected('Guided Yearly'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _FakeApi(_paid), custom: true);
    expect(_selected('Custom Yearly'), findsOneWidget);
  });

  testWidgets('an applied offer changes the total and goes to payment',
      (tester) async {
    final api = _FakeApi(_trial);
    final opened = await _pump(tester, api);
    await _apply(tester, 'POCKET10');
    expect(api.offers, ['POCKET10 guided_yearly new']);
    expect(_total('₹2,249.10'), findsOneWidget);
    await tester.tap(find.text('Continue to pay'));
    await tester.pumpAndSettle();
    expect(opened.last.queryParameters,
        {'plan': 'guided_yearly', 'offer': 'POCKET10'});
  });

  testWidgets('changing the plan or the code drops the offer', (tester) async {
    final opened = await _pump(tester, _FakeApi(_trial));
    await _apply(tester, 'POCKET10');
    await tester.enterText(find.byType(TextField), 'POCKET1');
    await tester.pumpAndSettle();
    expect(_total('₹2,499'), findsOneWidget);

    await _apply(tester, 'POCKET10');
    await tester.tap(find.text('Half-yearly'));
    await tester.pumpAndSettle();
    expect(_total('₹1,499'), findsOneWidget);
    await tester.tap(find.text('Continue to pay'));
    await tester.pumpAndSettle();
    expect(opened.last.queryParameters, {'plan': 'guided_half_yearly'});
  });

  testWidgets('a late offer answer does not change another plan',
      (tester) async {
    final api = _FakeApi(_trial)..hold = Completer<void>();
    await _pump(tester, api);
    await tester.enterText(find.byType(TextField), 'POCKET10');
    await tester.tap(find.text('Apply'));
    await tester.pump();
    await tester.tap(find.text('Monthly'));
    await tester.pump();
    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(_total('₹299'), findsOneWidget);
    expect(find.text('Offer applied.'), findsNothing);
  });

  testWidgets('a running paid plan cannot use an offer unless renewing',
      (tester) async {
    final api = _FakeApi(_paid);
    await _pump(tester, api);
    await _apply(tester, 'POCKET10');
    expect(api.offers, isEmpty);
    expect(find.text('Offer codes apply to new plans and renewals only.'),
        findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final renewing = _FakeApi(_paid, canRenew: true);
    await _pump(tester, renewing);
    await _apply(tester, 'POCKET10');
    expect(renewing.offers, ['POCKET10 guided_quarterly renew']);
  });

  test('only plans the backend accepts are offered', () {
    final plans = _plans.map(MembershipPlanOption.fromMap).toList();
    List<String> allowed(Map<String, dynamic>? row, {bool canRenew = false}) => [
          for (final p in membershipAllowedPlans(
            _data(row, canRenew: canRenew),
            plans,
          ))
            p.code,
        ];
    final custom = {..._paid, 'plan_code': 'custom_quarterly', 'kind': 'custom'};
    expect(allowed(null), hasLength(8));
    expect(allowed(_trial), hasLength(8));
    expect(allowed({..._paid, 'status': 'ended'}), hasLength(8));
    expect(allowed({..._paid, 'expires_at': '2020-01-01'}), hasLength(8));
    expect(allowed(_paid, canRenew: true), hasLength(8));
    expect(allowed(custom, canRenew: true), hasLength(8));
    expect(allowed(_paid), [
      'guided_half_yearly',
      'guided_yearly',
      'custom_monthly',
      'custom_quarterly',
      'custom_half_yearly',
      'custom_yearly',
    ]);
    expect(allowed(custom), ['custom_half_yearly', 'custom_yearly']);
    expect(allowed({...custom, 'plan_code': 'custom_yearly'}), isEmpty);
    // No longer sold: the dates give its length.
    expect(
      allowed({
        ...custom,
        'plan_code': 'custom_old',
        'starts_at': '2098-07-05',
      }),
      ['custom_half_yearly', 'custom_yearly'],
    );
  });

  test('offer codes follow the backend rule', () {
    String? intent(Map<String, dynamic>? row, String code, {bool can = false}) =>
        membershipOfferIntent(_data(row, canRenew: can), code);
    expect(intent(null, 'guided_yearly'), 'new');
    expect(intent(_trial, 'custom_yearly'), 'new');
    expect(intent({..._paid, 'status': 'ended'}, 'custom_yearly'), 'renew');
    expect(intent(_paid, 'guided_quarterly', can: true), 'renew');
    expect(intent(_paid, 'guided_yearly', can: true), isNull);
    expect(intent(_paid, 'custom_yearly'), isNull);
  });

  test('only a running paid Custom membership is active', () {
    bool active(Map<String, dynamic> change) =>
        membershipCustomActive(_data({..._paid, 'kind': 'custom', ...change}));
    expect(active({}), isTrue);
    expect(active({'kind': 'guided'}), isFalse);
    expect(active({'status': 'trial'}), isFalse);
    expect(active({'status': 'ended'}), isFalse);
    expect(active({'expires_at': '2020-01-01'}), isFalse);
  });

  testWidgets('the longest Custom plan has nothing to buy', (tester) async {
    await _pump(
      tester,
      _FakeApi({..._paid, 'plan_code': 'custom_yearly', 'kind': 'custom'}),
    );
    expect(find.text(membershipRenewLater), findsOneWidget);
    expect(find.text('Continue to pay'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('live Custom hides the Guided switch', (tester) async {
    await _pump(
      tester,
      _FakeApi({..._paid, 'plan_code': 'custom_monthly', 'kind': 'custom'}),
    );
    expect(find.text('Custom Plan'), findsOneWidget);
    expect(find.text('Guided Plan'), findsNothing);
  });

  testWidgets('a failed load shows Retry and no pay bar', (tester) async {
    await _pump(tester, _FakeApi(_trial)..failLoads = 1);
    expect(find.text('Continue to pay'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(_selected('Guided Yearly'), findsOneWidget);
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets('fits a 320 px phone at text scale $scale', (tester) async {
      await _pump(
        tester,
        _FakeApi(_trial),
        size: const Size(320, 568),
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Custom Plan'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('render for a visual check', (tester) async {
    await _pump(tester, _FakeApi(_trial), size: const Size(410, 788));
    await expectLater(
      find.byType(MembershipChangeScreen),
      matchesGoldenFile('../build/upgrade_guided.png'),
    );
    await tester.tap(find.text('Custom Plan'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MembershipChangeScreen),
      matchesGoldenFile('../build/upgrade_custom.png'),
    );
  }, skip: !autoUpdateGoldenFiles);
}
