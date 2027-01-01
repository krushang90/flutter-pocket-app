import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/app/app.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/pocket_ui_store.dart';
import 'package:pocket_app/core/storage/token_store.dart';
import 'package:pocket_app/core/theme/app_theme.dart';
import 'package:pocket_app/features/address/data/places_provider.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/equipment/data/home_equipment_catalog.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/onboarding/domain/signup_draft.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_controller.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Tokens implements TokenStore {
  @override
  Future<String?> readToken() async => 'live-token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements MemberApi {
  @override
  Future<Map<String, dynamic>> fetchMembership() async => {
    'plans': const [],
    'membership': {
      'plan_code': 'guided_monthly',
      'kind': 'guided',
      'status': 'active',
      'starts_at': '2026-12-01',
      'expires_at': '2099-01-01',
    },
    'invoices': const [],
    'days_left': 20,
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements PocketMemberRepository {
  _Repo(this.hold);

  final bool hold;

  @override
  final MemberApi memberApi = _Api();

  @override
  final ApiClient api = ApiClient(tokenStore: _Tokens());

  @override
  int lastExercisesChanged = 0;

  @override
  Future<Map<String, dynamic>> fetchNotifications() async => {
    'items': const [],
  };

  @override
  Future<Map<String, dynamic>> fetchEquipment({String? place}) async => {
    'equipment': const [],
  };

  @override
  Future<Map<String, dynamic>> fetchTodaySession() async => {
    'session': {'id': 'session-1', 'status': 'in_progress'},
    'exercises': [
      for (final key in ['one', 'two'])
        {
          'id': 'sex-$key',
          'exercise_id': 'cat-$key',
          'outcome': 'pending',
          'plan_block': 'core',
          'catalog': {'id': 'cat-$key', 'name': key, 'is_hold': hold},
          'plan_sets': 3,
          'plan_reps_max': hold ? 1 : 20,
          'hold_set_seconds': hold ? [45, 45, 60] : null,
          'rest_set_sec': 60,
          'rest_after_sec': 120,
          'set_logs': const [],
        },
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Catalog implements CatalogRepository {
  @override
  bool get apiConfigured => false;

  @override
  Future<List<CatalogCategory>> fetchEquipmentCategories() async => const [];

  @override
  Future<Map<String, String>> fetchContentMap() async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthController {
  _Auth(this.start);

  final AuthState start;

  @override
  AuthState build() => start;

  /// The splash screen calls it; the real one would sign in again.
  @override
  Future<void> bootstrap() async {}

  @override
  Future<void> signOut() async =>
      state = const AuthState(status: AuthStatus.unauthenticated);
}

class _Dashboard extends MemberDashboardController {
  @override
  Future<MemberDashboard> build() async => const MemberDashboard(
    stats: {},
    runtime: {},
    exercises: [],
    profile: {'id': 'm1', 'training_place': 'gym', 'full_name': 'Rahul'},
    planDays: [],
    todayDayIndex: 0,
    streak: 0,
    weekBars: [],
    hasActivePlan: true,
  );

  @override
  Future<void> refresh() async {}
}

class _Prefs extends Final9PrefsController {
  @override
  Final9PrefsUi build() =>
      const Final9PrefsUi(prefs: Final9Prefs(), ready: true);

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async => state = Final9PrefsUi(prefs: next, dirty: markDirty, ready: true);
}

class _Ui extends PocketUiController {
  @override
  PocketUiState build() => const PocketUiState();
}

class _NoSession extends WorkoutSessionController {
  @override
  WorkoutSessionUi build() => const WorkoutSessionUi();

  @override
  Future<void> bootstrap() async {}
}

class _App {
  _App(this.tester, this.container, this.router);

  final WidgetTester tester;
  final ProviderContainer container;
  final GoRouter router;

  String get path => router.state.uri.path;
  SignupDraft get draft => container.read(signupControllerProvider);

  /// Fixed pumps: workout screens keep ticking.
  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> go(String to) async {
    router.go(to);
    await settle();
  }

  Future<void> push(String to) async {
    router.push(to);
    await settle();
  }

  /// The phone's Back. False means Android closes the app.
  Future<bool> back() async {
    final handled = await tester.binding.handlePopRoute();
    await settle();
    return handled;
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }
}

/// The app's own router, so every route has its real screen.
Future<_App> _open(
  WidgetTester tester, {
  AuthState auth = const AuthState(status: AuthStatus.authenticated),
  SignupDraft? draft,
  bool inWorkout = false,
  bool hold = false,
}) async {
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (draft != null) 'pocket_signup_draft_v1': jsonEncode(draft.toJson()),
  });
  final repo = _Repo(hold);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      memberApiProvider.overrideWithValue(repo.memberApi),
      pocketMemberRepositoryProvider.overrideWithValue(repo),
      catalogRepositoryProvider.overrideWithValue(_Catalog()),
      placesProvider.overrideWith((ref, country) async => const {}),
      authControllerProvider.overrideWith(() => _Auth(auth)),
      memberDashboardProvider.overrideWith(_Dashboard.new),
      final9PrefsProvider.overrideWith(_Prefs.new),
      pocketUiProvider.overrideWith(_Ui.new),
      if (!inWorkout) workoutSessionProvider.overrideWith(_NoSession.new),
    ],
  );
  addTearDown(container.dispose);
  container.listen(signupControllerProvider, (_, _) {});
  await tester.pump();
  final router = container.read(routerProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  final app = _App(tester, container, router);
  await app.settle();
  if (inWorkout) {
    await container.read(workoutSessionProvider.notifier).bootstrap();
    await app.settle();
  }
  return app;
}

void main() {
  group('signup and login', () {
    testWidgets('signup goes one step back and keeps the answers', (
      tester,
    ) async {
      final draft = SignupDraft(fullName: 'Rahul Sharma', weightKg: 70);
      draft.stepIndex = 2;
      final app = await _open(
        tester,
        auth: const AuthState(status: AuthStatus.needsSignup),
        draft: draft,
      );
      expect(app.path, '/signup');
      expect(app.draft.stepIndex, 2);

      expect(await app.back(), isTrue);
      expect(app.draft.stepIndex, 1);
      expect(await app.back(), isTrue);
      expect(app.draft.stepIndex, 0);
      expect(app.path, '/signup');
      expect(app.draft.fullName, 'Rahul Sharma');
      expect(app.draft.weightKg, 70);

      expect(await app.back(), isTrue);
      expect(app.path, '/login');
      await app.close();
    });

    testWidgets('the equipment step goes back too', (tester) async {
      final draft = SignupDraft(trainPlace: 'gym');
      final step = draft.steps.indexOf(SignupStepId.equipment);
      draft.stepIndex = step;
      final app = await _open(
        tester,
        auth: const AuthState(status: AuthStatus.needsSignup),
        draft: draft,
      );
      expect(app.draft.current, SignupStepId.equipment);
      expect(await app.back(), isTrue);
      expect(app.draft.stepIndex, step - 1);
      await app.close();
    });

    testWidgets('OTP goes to login', (tester) async {
      final app = await _open(
        tester,
        auth: const AuthState(
          status: AuthStatus.awaitingOtp,
          phone: '9876543210',
        ),
      );
      await app.go('/otp');
      expect(await app.back(), isTrue);
      expect(app.path, '/login');
      await app.close();
    });

    testWidgets('OTP stays while the code is checked', (tester) async {
      final app = await _open(
        tester,
        auth: const AuthState(
          status: AuthStatus.awaitingOtp,
          phone: '9876543210',
          busy: true,
        ),
      );
      await app.go('/otp');
      expect(await app.back(), isTrue);
      expect(app.path, '/otp');
      await app.close();
    });

    testWidgets('email login goes to mobile login, which closes the app', (
      tester,
    ) async {
      final app = await _open(
        tester,
        auth: const AuthState(status: AuthStatus.unauthenticated),
      );
      await app.go('/login-email');
      expect(await app.back(), isTrue);
      expect(app.path, '/login');
      expect(await app.back(), isFalse);
      await app.close();
    });
  });

  testWidgets('the Email tab on login goes to the Mobile tab', (tester) async {
    final app = await _open(
      tester,
      auth: const AuthState(status: AuthStatus.unauthenticated),
    );
    expect(app.path, '/login');
    await tester.tap(find.text('Email'));
    await app.settle();
    expect(find.text('Verified email'), findsOneWidget);
    expect(await app.back(), isTrue);
    expect(find.text('Verified email'), findsNothing);
    expect(app.path, '/login');
    expect(await app.back(), isFalse);
    await app.close();
  });

  group('tabs', () {
    testWidgets('every tab goes Home, and Home closes the app', (tester) async {
      final app = await _open(tester);
      for (final tab in ['workout', 'plan-setup', 'settings']) {
        await app.go('/app/$tab');
        expect(app.path, '/app/$tab');
        expect(await app.back(), isTrue, reason: tab);
        expect(app.path, '/app/home', reason: tab);
      }
      expect(await app.back(), isFalse);
      await app.close();
    });

    testWidgets('an open sheet closes first', (tester) async {
      final app = await _open(tester);
      await app.go('/app/settings');
      showModalBottomSheet<void>(
        context: tester.element(find.text('My Body')),
        builder: (_) => const Text('SHEET'),
      );
      await app.settle();
      expect(find.text('SHEET'), findsOneWidget);
      expect(await app.back(), isTrue);
      expect(find.text('SHEET'), findsNothing);
      expect(app.path, '/app/settings');
      expect(await app.back(), isTrue);
      expect(app.path, '/app/home');
      await app.close();
    });

    testWidgets('a sheet left open on Home gets Back, not the phone', (
      tester,
    ) async {
      // What Android is told: false means it closes the app by itself.
      bool? appHandlesBack;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            appHandlesBack = call.arguments as bool;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final app = await _open(tester);
      await app.go('/app/settings');
      expect(appHandlesBack, isTrue);
      await app.go('/app/home');
      expect(appHandlesBack, isFalse);

      showModalBottomSheet<void>(
        context: tester.element(find.text('Muscle focus')),
        builder: (_) => const Text('SHEET'),
      );
      await app.settle();
      expect(appHandlesBack, isTrue);
      await app.go('/app/workout');
      await app.go('/app/home');
      expect(appHandlesBack, isTrue);

      expect(await app.back(), isTrue);
      expect(find.text('SHEET'), findsNothing);
      expect(app.path, '/app/home');
      expect(appHandlesBack, isFalse);
      expect(await app.back(), isFalse);
      await app.close();
    });

    testWidgets('a running workout still asks before leaving', (tester) async {
      final app = await _open(tester, inWorkout: true);
      await app.go('/app/workout');
      expect(await app.back(), isTrue);
      expect(find.text('Pause workout'), findsOneWidget);
      expect(app.path, '/app/workout');
      expect(await app.back(), isTrue);
      expect(find.text('Pause workout'), findsNothing);
      expect(app.path, '/app/workout');
      await app.close();
    });
  });

  group('pages', () {
    testWidgets('a page goes to the one below, or to its own fallback', (
      tester,
    ) async {
      final app = await _open(tester);
      await app.push('/app/help');
      await app.push('/app/name');
      expect(await app.back(), isTrue);
      expect(app.path, '/app/help');
      expect(await app.back(), isTrue);
      expect(app.path, '/app/home');

      for (final (page, fallback) in [
        ('/app/name', '/app/settings'),
        ('/app/calendar-focus', '/app/home'),
        ('/app/membership', '/app/home'),
        ('/app/partner-gym', '/app/plan-setup'),
      ]) {
        await app.go(page);
        expect(app.path, page);
        expect(await app.back(), isTrue, reason: page);
        expect(app.path, fallback, reason: page);
      }
      await app.close();
    });
  });

  group('workout', () {
    testWidgets('the log screen goes to the list, not the page below', (
      tester,
    ) async {
      final app = await _open(tester, inWorkout: true);
      await app.push('/app/help');
      await app.push('/app/workout-log');
      expect(await app.back(), isTrue);
      expect(app.path, '/app/workout');
      await app.close();
    });

    testWidgets('the hold screen goes to the list', (tester) async {
      final app = await _open(tester, inWorkout: true, hold: true);
      await app.push('/app/help');
      await app.push('/app/workout-hold');
      expect(await app.back(), isTrue);
      expect(app.path, '/app/workout');
      await app.close();
    });

    testWidgets('the exercise guide goes back to the log screen', (
      tester,
    ) async {
      final app = await _open(tester, inWorkout: true);
      await app.push('/app/workout-log');
      await app.push('/app/workout-body');
      expect(await app.back(), isTrue);
      expect(app.path, '/app/workout-log');
      await app.close();
    });

    testWidgets('rest goes to the list', (tester) async {
      final app = await _open(tester);
      // 0.8 s: the page is open, and its 1 s timer has not left it yet.
      await app.push('/app/workout-rest');
      expect(app.path, '/app/workout-rest');
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(app.path, '/app/workout');
      await app.close();
    });
  });
}
