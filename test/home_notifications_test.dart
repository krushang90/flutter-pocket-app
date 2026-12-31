import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/home_screen.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/home/presentation/notifications_screen.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _expires = '2027-01-07';
const _channel = MethodChannel('pocket/notifications');

MemberDashboard _dash({
  int? days,
  bool ended = false,
  bool autoRenew = false,
  String? kind,
  String expires = _expires,
}) =>
    MemberDashboard(
      stats: const {},
      runtime: const {},
      exercises: const [],
      profile: const {'id': 'm1', 'name': 'Asha'},
      planDays: const [],
      todayDayIndex: 0,
      streak: 0,
      weekBars: const [],
      hasActivePlan: true,
      today: {
        'membership_days_left': days,
        'membership_expires_at': expires,
        'membership_ended': ended,
        'membership_auto_renew': autoRenew,
        'membership_kind': kind,
      },
    );

Map<String, dynamic> _row(String kind, String body, {String id = 'b1'}) => {
      'id': id,
      'kind': kind,
      'title': 'Backend $kind',
      'body': body,
      'read_at': null,
    };

class _FakeApi implements MemberApi {
  _FakeApi(this.membership);

  final Map<String, dynamic>? membership;

  @override
  Future<Map<String, dynamic>> fetchMembership() async =>
      membership ?? (throw Exception('membership offline'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _customActive = {
  'membership': {'kind': 'custom', 'status': 'active'},
  'needs_custom_setup': false,
};

class _FakeRepo implements PocketMemberRepository {
  _FakeRepo(this.rows, {this.fail = false});

  final List<Map<String, dynamic>> rows;
  final bool fail;
  final marked = <String>[];
  var failRead = false;
  Completer<void>? readGate;

  @override
  Future<Map<String, dynamic>> fetchNotifications() async {
    if (fail) throw Exception('offline');
    return {
      'items': [
        for (final row in rows)
          {...row, if (marked.contains(row['id'])) 'read_at': '2026-12-31'},
      ],
    };
  }

  @override
  Future<void> markNotificationRead(String id) async {
    await readGate?.future;
    if (failRead) throw Exception('read failed');
    marked.add(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDashboard extends MemberDashboardController {
  _FakeDashboard(this.data);
  final MemberDashboard data;

  @override
  Future<MemberDashboard> build() async => data;

  @override
  Future<void> refresh() async {}
}

class _FakePrefs extends Final9PrefsController {
  @override
  Final9PrefsUi build() => const Final9PrefsUi(prefs: Final9Prefs());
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

/// Android's answer to "are notifications on" and to the permission dialog.
var _phoneOn = true;
var _grant = false;
final _phoneCalls = <String>[];

Future<_FakeRepo> _pump(
  WidgetTester tester, {
  required MemberDashboard dashboard,
  List<Map<String, dynamic>> rows = const [],
  bool fail = false,
  Size size = const Size(400, 1600),
  double scale = 1,
  String start = '/app/home',
  Map<String, dynamic>? membership = const {'can_renew': false},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _FakeRepo(rows, fail: fail);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      pocketMemberRepositoryProvider.overrideWithValue(repo),
      memberApiProvider.overrideWithValue(_FakeApi(membership)),
      memberDashboardProvider.overrideWith(() => _FakeDashboard(dashboard)),
      final9PrefsProvider.overrideWith(_FakePrefs.new),
      pocketUiProvider.overrideWith(_FakeUi.new),
      workoutSessionProvider.overrideWith(_FakeSession.new),
    ],
  );
  addTearDown(container.dispose);
  container.listen(memberDashboardProvider, (_, _) {});
  Widget page(String name) => Scaffold(body: Text(name));
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(path: '/app/home', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/app/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(path: '/app/membership', builder: (_, _) => page('MEMBERSHIP')),
      GoRoute(path: '/app/plan-ended', builder: (_, _) => page('PLAN ENDED')),
      GoRoute(path: '/app/plan-setup', builder: (_, _) => page('PLAN SETUP')),
      GoRoute(
        path: '/app/custom-plans',
        builder: (_, _) => page('CUSTOM PLANS'),
      ),
      GoRoute(
        path: '/app/membership-change',
        builder: (_, state) =>
            page('OFFER custom=${state.uri.queryParameters['custom']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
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
  return repo;
}

Finder _badge(String count) => find.descendant(
      of: find.ancestor(
        of: find.byIcon(Icons.notifications_none),
        matching: find.byType(Stack),
      ).first,
      matching: find.text(count),
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openBell(WidgetTester tester) =>
    _tap(tester, find.byIcon(Icons.notifications_none));

Future<void> _back(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Outfit-Variable.ttf');
    final bytes = await font.readAsBytes();
    await (FontLoader('Outfit')
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _phoneOn = true;
    _grant = false;
    _phoneCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      _phoneCalls.add(call.method);
      if (call.method == 'areEnabled') return _phoneOn;
      if (call.method == 'request') return _phoneOn = _grant;
      return null;
    });
  });

  group('app-made membership notice', () {
    List<Map<String, dynamic>> merge(
      MemberDashboard dashboard, [
      List<Map<String, dynamic>> backend = const [],
    ]) =>
        mergeNotices(
          dashboard: dashboard,
          backend: backend,
          remindersOn: true,
          local: const LocalNoticeState(),
        );

    test('shows from 7 days left, and is new again at 3', () {
      expect(merge(_dash(days: 15)), isEmpty);
      expect(merge(_dash(days: 8)), isEmpty);
      expect(merge(_dash()), isEmpty);
      final ids = [
        for (final days in [7, 4, 3, 0])
          merge(_dash(days: days)).single['id'],
      ];
      expect(ids[0], ids[1]);
      expect(ids[2], ids[3]);
      expect(ids.toSet(), hasLength(2));
      expect(
        merge(_dash(days: 7)).single['body'],
        'Your plan ends on $_expires. 7 days left.',
      );
      expect(merge(_dash(days: 1)).single['body'], contains('1 day left.'));
    });

    test('is not repeated when the backend already sent it', () {
      final renewal = _row('renewal', 'Your plan ends on $_expires. Renew.');
      expect(merge(_dash(days: 3), [renewal]), [renewal]);
      final ended = _row('plan_ended', 'Your plan ended on $_expires. Renew.');
      expect(merge(_dash(days: -1, ended: true), [ended]), [ended]);
    });

    test("last month's backend row does not hide it", () {
      final old = _row('plan_ended', 'Your plan ended on 2026-12-07. Renew.');
      final items = merge(_dash(days: -1, ended: true), [old]);
      expect(items, hasLength(2));
      expect(items.first['body'], contains('ended on $_expires'));
    });

    test('a failed payment does not name a future end date', () {
      final item = merge(_dash(days: 20, ended: true)).single;
      expect(item['title'], 'Your plan has ended');
      expect(item['body'], isNot(contains(_expires)));
    });

    test('auto-renew says renews, also for the backend row', () {
      final own = merge(_dash(days: 7, autoRenew: true)).single;
      expect(own['body'], 'Your plan renews on $_expires.');
      final sent = merge(
        _dash(days: 3, autoRenew: true),
        [_row('renewal', 'Your plan ends on $_expires. Renew.')],
      ).single;
      expect(sent['id'], 'b1');
      expect(sent['body'], 'Your plan renews on $_expires.');
      expect(sent['auto_renew'], isTrue);
    });
  });

  testWidgets('Home shows no notice cards, only the bell number', (tester) async {
    _phoneOn = false;
    await _pump(
      tester,
      dashboard: _dash(days: 7),
      rows: [_row('custom_plan', 'Choose your own muscles.')],
    );
    expect(find.textContaining('days left'), findsNothing);
    expect(find.textContaining('Phone notifications'), findsNothing);
    expect(find.textContaining('Custom Plan'), findsNothing);
    expect(find.text('Renew'), findsNothing);
    expect(_badge('3'), findsOneWidget);

    await _openBell(tester);
    expect(find.textContaining('7 days left'), findsOneWidget);
    expect(find.text('Phone notifications are off'), findsOneWidget);
    expect(find.text('Backend custom_plan'), findsOneWidget);
  });

  testWidgets('ended plan: no card, main button is Renew', (tester) async {
    await _pump(tester, dashboard: _dash(days: -1, ended: true));
    expect(find.textContaining('ended on'), findsNothing);
    expect(find.text('Renew'), findsOneWidget);

    await _openBell(tester);
    await _tap(tester, find.text('Your plan has ended'));
    expect(find.text('PLAN ENDED'), findsOneWidget);
  });

  testWidgets('reading lowers the bell number', (tester) async {
    final repo = await _pump(
      tester,
      dashboard: _dash(days: 7),
      rows: [_row('welcome', 'Hello')],
    );
    expect(_badge('2'), findsOneWidget);

    await _openBell(tester);
    await _tap(tester, find.text('Plan renewal'));
    expect(find.text('MEMBERSHIP'), findsOneWidget);
    expect(repo.marked, isEmpty);
    await _back(tester);
    await _tap(tester, find.text('Backend welcome'));
    expect(repo.marked, ['b1']);
    await _back(tester);
    expect(_badge('2'), findsNothing);
    expect(_badge('1'), findsNothing);
  });

  testWidgets('Turn on: allowed removes the notice', (tester) async {
    _phoneOn = false;
    _grant = true;
    await _pump(tester, dashboard: _dash());
    expect(_badge('1'), findsOneWidget);
    await _openBell(tester);
    await _tap(tester, find.text('Turn on'));
    expect(find.text('No notifications yet.'), findsOneWidget);
    expect(_phoneCalls, isNot(contains('openSettings')));
    await _back(tester);
    expect(_badge('1'), findsNothing);
  });

  testWidgets('Turn on: refused opens settings and stays as read', (tester) async {
    _phoneOn = false;
    final repo = await _pump(tester, dashboard: _dash());
    await _openBell(tester);
    await _tap(tester, find.text('Turn on'));
    expect(_phoneCalls, contains('openSettings'));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Phone notifications are off'), findsOneWidget);
    expect(repo.marked, isEmpty);
    await _back(tester);
    expect(_badge('1'), findsNothing);

    // Turned on in phone settings, then back to the app.
    _phoneOn = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await _openBell(tester);
    expect(find.text('No notifications yet.'), findsOneWidget);
  });

  testWidgets('backend failure: Retry in the list, bell still counts', (tester) async {
    await _pump(tester, dashboard: _dash(days: 7), fail: true);
    expect(_badge('1'), findsOneWidget);
    await _openBell(tester);
    expect(find.text('Retry'), findsOneWidget);
  });

  group('notice buttons', () {
    final custom = _row('custom_plan', 'Choose your own muscles.');
    FontWeight? weight(WidgetTester tester, String title) =>
        tester.widget<Text>(find.text(title)).style?.fontWeight;

    Future<_FakeRepo> open(
      WidgetTester tester,
      Map<String, dynamic> row, {
      MemberDashboard? dashboard,
      Map<String, dynamic>? membership = const {'can_renew': false},
    }) =>
        _pump(
          tester,
          dashboard: dashboard ?? _dash(days: 20, kind: 'guided'),
          rows: [row],
          start: '/app/notifications',
          membership: membership,
        );

    testWidgets('View offer opens the offer, Back returns', (tester) async {
      final repo = await open(tester, custom);
      await _tap(tester, find.text('View offer'));
      expect(find.text('OFFER custom=1'), findsOneWidget);
      expect(repo.marked, ['b1']);
      await _back(tester);
      expect(find.text('Notifications'), findsOneWidget);
      expect(weight(tester, 'Backend custom_plan'), FontWeight.w600);
    });

    testWidgets('a failed read still opens and stays unread', (tester) async {
      final repo = await open(tester, custom);
      repo.failRead = true;
      await _tap(tester, find.text('View offer'));
      expect(find.text('OFFER custom=1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _back(tester);
      expect(weight(tester, 'Backend custom_plan'), FontWeight.w800);
      repo.failRead = false;
      await _tap(tester, find.text('View offer'));
      expect(repo.marked, ['b1']);
    });

    testWidgets('a slow read does not hold the page', (tester) async {
      final repo = await open(tester, custom);
      repo.readGate = Completer<void>();
      await _tap(tester, find.text('View offer'));
      expect(find.text('OFFER custom=1'), findsOneWidget);
      expect(repo.marked, isEmpty);
      repo.readGate!.complete();
      await tester.pumpAndSettle();
      expect(repo.marked, ['b1']);
    });

    testWidgets('an active Custom member opens Custom plans', (tester) async {
      await open(tester, custom, dashboard: _dash(days: 20, kind: 'custom'));
      expect(find.text('View offer'), findsNothing);
      await _tap(tester, find.text('Open Custom plans'));
      expect(find.text('CUSTOM PLANS'), findsOneWidget);
    });

    testWidgets('an ended Custom member sees View offer', (tester) async {
      await open(
        tester,
        custom,
        dashboard: _dash(days: -1, ended: true, kind: 'custom'),
      );
      expect(find.text('View offer'), findsOneWidget);
    });

    testWidgets('View offer skips payment when Custom is active', (tester) async {
      final repo = await open(tester, custom, membership: _customActive);
      await _tap(tester, find.text('View offer'));
      expect(find.text('CUSTOM PLANS'), findsOneWidget);
      expect(repo.marked, ['b1']);
    });

    testWidgets('View offer says why when the check fails', (tester) async {
      await open(tester, custom, membership: null);
      // The notice closes by itself, so do not settle after this tap.
      await tester.tap(find.text('View offer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.textContaining('membership offline'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });

    testWidgets('no Renew label when can_renew is false', (tester) async {
      await open(
        tester,
        _row('renewal', 'Your plan ends on $_expires. Renew.'),
        dashboard: _dash(days: 3),
      );
      expect(find.text('Renew'), findsNothing);
    });

    for (final fail in [false, true]) {
      testWidgets('Renew opens Membership, read fails: $fail', (tester) async {
        final repo = await open(
          tester,
          _row('renewal', 'Your plan ends on $_expires. Renew.'),
          dashboard: _dash(days: 3),
          membership: const {'can_renew': true},
        );
        repo.failRead = fail;
        await _tap(tester, find.text('Renew'));
        expect(find.text('MEMBERSHIP'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('list fits at 320 px, text 1.5', (tester) async {
    _phoneOn = false;
    await _pump(
      tester,
      dashboard: _dash(days: 7),
      rows: [_row('custom_plan', 'Choose your own muscles for each day.')],
      size: const Size(320, 900),
      scale: 1.5,
      start: '/app/notifications',
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Turn on'), findsOneWidget);
  });
}
