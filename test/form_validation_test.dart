import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/network/api_client.dart';
import 'package:pocket_app/core/network/catalog_api.dart';
import 'package:pocket_app/core/network/member_api.dart';
import 'package:pocket_app/core/storage/token_store.dart';
import 'package:pocket_app/core/theme/app_colors.dart';
import 'package:pocket_app/core/theme/app_theme.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/address/data/places_provider.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/auth/presentation/auth_controller.dart';
import 'package:pocket_app/features/auth/presentation/login_email_screen.dart';
import 'package:pocket_app/features/auth/presentation/login_screen.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/equipment/data/home_equipment_catalog.dart';
import 'package:pocket_app/features/home/data/pocket_member_repository.dart';
import 'package:pocket_app/features/home/presentation/body_weight_sheet.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/onboarding/domain/signup_draft.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_controller.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_flow_screen.dart';
import 'package:pocket_app/features/plan_setup/data/final9_prefs_store.dart';
import 'package:pocket_app/features/settings/presentation/membership_screen.dart';
import 'package:pocket_app/features/settings/presentation/my_voice_screen.dart';
import 'package:pocket_app/features/settings/presentation/profile_gate.dart';
import 'package:pocket_app/features/settings/presentation/settings_flow_screens.dart';
import 'package:pocket_app/features/settings/presentation/settings_screen.dart';
import 'package:pocket_app/features/workout/presentation/workout_flow_screens.dart';
import 'package:pocket_app/features/workout/presentation/workout_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Tokens implements TokenStore {
  @override
  Future<String?> readToken() async => 'live-token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CatalogApi implements CatalogApi {
  List<Map<String, dynamic>> topics = const [];

  @override
  Future<List<Map<String, dynamic>>> fetchVoiceTopics() async => topics;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Catalog implements CatalogRepository {
  @override
  bool get apiConfigured => false;

  @override
  Future<List<CatalogCategory>> fetchEquipmentCategories() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records every call that would reach the server.
class _Api implements MemberApi {
  final calls = <String>[];
  var fail = false;

  Future<Map<String, dynamic>> _call(String text) async {
    calls.add(text);
    if (fail) throw ApiFailure('Server says no.');
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> requestMemberOtp(String phone) =>
      _call('otp $phone');

  @override
  Future<Map<String, dynamic>> requestPhoneChange(String phone) =>
      _call('phone $phone');

  @override
  Future<Map<String, dynamic>> verifyPhoneChange({
    required String phone,
    required String code,
  }) => _call('phone-verify $phone $code');

  @override
  Future<Map<String, dynamic>> requestEmailChange(String email) =>
      _call('email $email');

  @override
  Future<Map<String, dynamic>> verifyEmailChange({
    required String email,
    required String code,
  }) => _call('email-verify $email $code');

  @override
  Future<Map<String, dynamic>> postVoice(Map<String, dynamic> body) =>
      _call('voice ${body['topic_code']} ${body['message']}');

  @override
  Future<Map<String, dynamic>> fetchMembership() async => {
    'plans': [
      {
        'code': 'guided_monthly',
        'name': 'Guided Monthly',
        'duration_days': 30,
        'kind': 'guided',
        'price_inr': 299,
      },
    ],
    'membership': null,
    'can_renew': false,
    'can_upgrade_to_custom': false,
  };

  @override
  Future<Map<String, dynamic>> applyMembershipOffer({
    required String code,
    required String planCode,
    required String intent,
  }) async {
    await _call('offer $code');
    return {'amount_inr': 250};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements PocketMemberRepository {
  _Repo(this.memberApi);

  @override
  final _Api memberApi;

  @override
  final _CatalogApi catalogApi = _CatalogApi();

  @override
  final ApiClient api = ApiClient(tokenStore: _Tokens());

  Map<String, dynamic>? saved;
  Object reps = 20;
  final logged = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    final result = await memberApi._call('profile ${data.keys.join(',')}');
    saved = data;
    return result;
  }

  @override
  Future<Map<String, dynamic>> deleteAccount({String code = '123456'}) =>
      memberApi._call('delete $code');

  @override
  Future<Map<String, dynamic>> fetchTodaySession() async => {
    'session': {'id': 'session-1', 'status': 'in_progress'},
    'exercises': [
      for (final key in ['crunch', 'twist'])
        {
          'id': 'sex-$key',
          'exercise_id': 'cat-$key',
          'outcome': 'pending',
          'plan_block': 'core',
          'catalog': {'id': 'cat-$key', 'name': key, 'is_hold': false},
          'plan_sets': 2,
          'plan_reps_max': reps,
          'planned_seconds': 600,
          'rest_set_sec': 60,
          'rest_after_sec': 0,
          'set_logs': const [],
        },
    ],
  };

  @override
  Future<Map<String, dynamic>> logNestSets(
    String sessionId,
    String sessionExerciseId, {
    required List<Map<String, dynamic>> sets,
    String? outcome,
  }) async {
    logged
      ..clear()
      ..addAll(sets);
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> postWorkoutProgress(
    Map<String, dynamic> data,
  ) async => {'ok': true};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthController {
  _Auth(this.calls);

  final List<String> calls;

  @override
  Future<bool> requestOtp(String rawPhone) async {
    calls.add('login $rawPhone');
    return false;
  }

  @override
  Future<bool> requestEmailOtp(String rawEmail) async {
    calls.add('login $rawEmail');
    return false;
  }

  @override
  Future<bool> finishSignup(SignupDraft draft) async {
    calls.add('signup ${draft.fullName}');
    return false;
  }

  @override
  Future<void> signOut() async {
    calls.add('sign-out');
    state = AuthState.initial;
  }
}

class _Dashboard extends MemberDashboardController {
  _Dashboard(this.profile, [this.load]);

  final Map<String, dynamic> profile;

  /// Runs before each load; can wait or throw.
  final Future<void> Function()? load;

  @override
  Future<MemberDashboard> build() => _get();

  Future<MemberDashboard> _get() async {
    await load?.call();
    return _data();
  }

  MemberDashboard _data() => MemberDashboard(
    stats: const {},
    runtime: const {},
    exercises: const [],
    profile: profile,
    planDays: const [],
    todayDayIndex: 0,
    streak: 0,
    weekBars: const [],
  );

  @override
  Future<void> refresh() async {
    if (load != null) state = await AsyncValue.guard(_get);
  }
}

class _Prefs extends Final9PrefsController {
  _Prefs(this.unit);

  final String unit;

  @override
  Final9PrefsUi build() =>
      Final9PrefsUi(prefs: Final9Prefs(weightUnit: unit), ready: true);

  @override
  Future<void> patch(
    Final9Prefs next, {
    bool markDirty = true,
    bool markHealthDirty = false,
  }) async => state = Final9PrefsUi(prefs: next, dirty: markDirty, ready: true);
}

class _App {
  _App(this.tester, this.container, this.api, this.repo);

  final WidgetTester tester;
  final ProviderContainer container;
  final _Api api;
  final _Repo repo;

  List<String> get calls => api.calls;
  SignupDraft get draft => container.read(signupControllerProvider);

  /// Fixed pumps: busy buttons spin and notices close by themselves.
  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(String text) async {
    final finder = find.text(text).last;
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle();
  }

  Future<void> type(Finder field, String text) async {
    await tester.enterText(field, text);
    await settle();
  }

  /// Lets notices and delayed saves finish.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }
}

const _places = {
  'Maharashtra': ['Mumbai', 'Pune'],
};

Future<_App> _open(
  WidgetTester tester,
  Widget screen, {
  SignupDraft? draft,
  Map<String, dynamic> profile = const {},
  Future<void> Function()? load,
  String unit = 'kg',
  Size size = const Size(400, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (draft != null) 'pocket_signup_draft_v1': jsonEncode(draft.toJson()),
  });
  final api = _Api();
  final repo = _Repo(api);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      catalogRepositoryProvider.overrideWithValue(_Catalog()),
      placesProvider.overrideWith((ref, country) async => _places),
      memberApiProvider.overrideWithValue(api),
      pocketMemberRepositoryProvider.overrideWithValue(repo),
      memberDashboardProvider.overrideWith(() => _Dashboard(profile, load)),
      authControllerProvider.overrideWith(() => _Auth(api.calls)),
      final9PrefsProvider.overrideWith(() => _Prefs(unit)),
    ],
  );
  addTearDown(container.dispose);
  container.listen(memberDashboardProvider, (_, _) {});
  container.listen(signupControllerProvider, (_, _) {});
  if (load == null) {
    await tester.runAsync(() => container.read(memberDashboardProvider.future));
  }
  await tester.pump();
  final router = GoRouter(
    initialLocation: '/start/form',
    routes: [
      GoRoute(
        path: '/start',
        builder: (_, _) => const Scaffold(body: Text('LEFT')),
        routes: [GoRoute(path: 'form', builder: (_, _) => screen)],
      ),
      for (final path in [
        '/app/home',
        '/app/workout',
        '/app/my-voice-sent',
        '/deletion-requested',
        '/login',
      ])
        GoRoute(path: path, builder: (_, _) => Scaffold(body: Text(path))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  final app = _App(tester, container, api, repo);
  await app.settle();
  return app;
}

SignupDraft _at(SignupStepId step, [SignupDraft? from]) {
  final draft = from ?? SignupDraft();
  return draft..stepIndex = draft.steps.indexOf(step);
}

SignupDraft _complete() => SignupDraft(
  platformConsent: true,
  fullName: 'Rahul Sharma',
  dateOfBirth: '1995-05-05',
  buildingName: '12, MG Road',
  area: 'Shivajinagar',
  city: 'Pune',
  stateName: 'Maharashtra',
  postalCode: '411005',
  weightKg: 70,
  heightCm: 170,
  injuriesNone: true,
  medicalNone: true,
);

Finder _field(String hint) =>
    find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

Finder get _otp => find.descendant(
  of: find.byType(PocketOtpBoxes),
  matching: find.byType(TextField),
);

const _india = {
  'city': '12 MG Road, Kothrud, Pune, 411005, Maharashtra, India',
  'address_country': 'India',
};

void main() {
  group('login', () {
    testWidgets('mobile: error at the field, then any 10 digits work', (
      tester,
    ) async {
      final app = await _open(tester, const LoginScreen());
      await app.tap('Get OTP');
      expect(find.text('Enter your mobile number.'), findsOneWidget);

      await app.type(_field('98765 43210'), '45612');
      expect(find.text('Enter a 10-digit mobile number.'), findsOneWidget);
      expect(app.calls, isEmpty);

      await app.type(_field('98765 43210'), '4561237891');
      expect(find.text('Enter a 10-digit mobile number.'), findsNothing);
      await app.tap('Get OTP');
      expect(app.calls, ['login 4561237891']);
    });

    testWidgets('email tab and email screen', (tester) async {
      var app = await _open(tester, const LoginScreen());
      await app.tap('Email');
      await app.type(_field('you@email.com'), 'a@b');
      await app.tap('Get OTP');
      expect(find.textContaining('valid email'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.type(_field('you@email.com'), 'a@b.com');
      expect(find.textContaining('valid email'), findsNothing);
      await app.tap('Get OTP');
      expect(app.calls, ['login a@b.com']);
      await app.close();

      app = await _open(tester, const LoginEmailScreen());
      await app.tap('Get OTP');
      expect(find.text('Enter your email.'), findsOneWidget);
      expect(app.calls, isEmpty);
    });
  });

  group('signup', () {
    testWidgets('About shows every problem together', (tester) async {
      final app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.about),
      );
      expect(find.text('Enter your name.'), findsNothing);
      await app.type(_field('name@example.com'), 'a@b');
      await app.tap('Next');
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(find.text('Select your date of birth.'), findsOneWidget);
      expect(find.textContaining('valid email'), findsOneWidget);
      expect(app.draft.current, SignupStepId.about);

      // Digits never enter the name.
      await app.type(_field('Rahul Sharma'), 'Rahul1');
      expect(app.draft.fullName, 'Rahul');
      expect(find.text('Enter your name.'), findsNothing);
      await app.type(_field('name@example.com'), '');
      app.container
          .read(signupControllerProvider.notifier)
          .set((d) => d.dateOfBirth = '1995-05-05');
      await app.settle();
      await app.tap('Next');
      expect(app.draft.current, SignupStepId.address);
      // The new step starts without errors.
      expect(find.text('Enter your area.'), findsNothing);
    });

    testWidgets('a minor needs a guardian name and tick', (tester) async {
      final now = DateTime.now();
      final app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(
          SignupStepId.about,
          _complete()..dateOfBirth = '${now.year - 15}-01-01',
        ),
      );
      await app.tap('Next');
      await app.tap('Agree and continue');
      expect(find.text("Enter the guardian's name."), findsOneWidget);
      expect(find.text('Tick the box to agree.'), findsOneWidget);
      await app.type(_field('Anil Sharma'), 'Anil');
      await app.tap(
        'I am the parent / guardian and agree to the above for this member.',
      );
      await app.tap('Agree and continue');
      expect(app.draft.guardianName, 'Anil');
      expect(app.draft.current, SignupStepId.address);
    });

    testWidgets('Address: an error for each field, PIN by country', (
      tester,
    ) async {
      final app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.address),
      );
      await app.tap('Next');
      for (final text in [
        'Enter your house / flat and street.',
        'Enter your area.',
        'Select your state.',
        'Select your city.',
        'Enter your PIN code.',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await app.type(_field('411005'), '4110a05x9');
      expect(app.draft.postalCode, isEmpty);
      await app.type(_field('411005'), '011005');
      expect(find.text("PIN code can't start with 0."), findsOneWidget);
      app.container
          .read(signupControllerProvider.notifier)
          .set((d) => d.country = 'Canada');
      await app.settle();
      expect(find.text('Enter a valid Postal code.'), findsOneWidget);
      expect(app.draft.current, SignupStepId.address);
    });

    testWidgets('Body: a cleared value is not replaced by the old one', (
      tester,
    ) async {
      final app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.body, _complete()),
      );
      await app.type(find.byType(TextField).first, '');
      expect(find.text('–'), findsOneWidget);
      await app.tap('ft / in');
      await app.type(_field('in'), '12');
      await app.tap('Next');
      expect(find.text('Enter your weight.'), findsOneWidget);
      expect(find.text('Use 0 to 11.'), findsOneWidget);
      expect(app.draft.current, SignupStepId.body);

      await app.type(find.byType(TextField).first, '70.5');
      await app.type(_field('in'), '11');
      await app.tap('Next');
      expect(app.draft.current, SignupStepId.duration);
      expect(app.draft.weightKg, 70.5);
    });

    testWidgets('an old draft with a bad answer goes back to that step', (
      tester,
    ) async {
      final app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.safety, _complete()..postalCode = '4110'),
      );
      await app.tap('I understand');
      expect(app.calls, isEmpty);
      expect(app.draft.current, SignupStepId.address);
      expect(find.text('Enter a 6-digit PIN code.'), findsOneWidget);
      await app.close();

      final good = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.safety, _complete()),
      );
      await good.tap('I understand');
      expect(good.calls, ['signup Rahul Sharma']);
    });
  });

  group('settings', () {
    testWidgets('Name', (tester) async {
      final app = await _open(tester, const NameEditScreen());
      await app.tap('Save');
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.type(_field('Rahul Sharma'), 'राहुल');
      app.api.fail = true;
      await app.tap('Save');
      expect(find.text('Server says no.'), findsOneWidget);
      app.api.fail = false;
      await app.tap('Save');
      expect(app.repo.saved, {'full_name': 'राहुल'});
      expect(find.text('LEFT'), findsOneWidget);
      await app.close();
    });

    testWidgets('Address', (tester) async {
      final app = await _open(
        tester,
        const AddressEditScreen(),
        profile: _india,
      );
      await app.type(_field('411005'), '41100');
      await app.type(_field('Shivajinagar'), '');
      await app.tap('Save');
      expect(find.text('Enter a 6-digit PIN code.'), findsOneWidget);
      expect(find.text('Enter your area.'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.type(_field('411005'), '411038');
      await app.type(_field('Shivajinagar'), 'Karve, Nagar');
      await app.tap('Save');
      expect(
        app.repo.saved?['address_line'],
        '12 MG Road, Karve Nagar, Pune, 411038, Maharashtra, India',
      );
      await app.close();
    });

    testWidgets('Date of birth under 13 is refused', (tester) async {
      final app = await _open(
        tester,
        const DobEditScreen(),
        profile: {'date_of_birth': '${DateTime.now().year - 5}-01-01'},
      );
      await app.tap('Save');
      expect(find.text('You must be at least 13 years old.'), findsOneWidget);
      expect(app.calls, isEmpty);
      // The picker opens at an allowed date.
      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await app.settle();
      await app.tap('OK');
      expect(find.text('You must be at least 13 years old.'), findsNothing);
      await app.close();
    });

    testWidgets('Gender stays open when saving fails', (tester) async {
      final app = await _open(
        tester,
        const GenderEditScreen(),
        profile: {'gender': 'male'},
      );
      app.api.fail = true;
      await app.tap('Save');
      expect(find.text('Server says no.'), findsOneWidget);
      expect(find.text('LEFT'), findsNothing);
      await app.close();
    });

    testWidgets('My Body shows kg as lb and saves it back unchanged', (
      tester,
    ) async {
      final app = await _open(
        tester,
        const MyBodyScreen(),
        profile: {'height_cm': 170, 'weight_kg': 70},
        unit: 'lb',
      );
      expect(find.widgetWithText(TextField, '154'), findsOneWidget);
      await app.type(find.byType(TextField).first, '30');
      await app.type(find.byType(TextField).last, '');
      await app.tap('Save');
      expect(find.text('Enter a weight from 44 to 660 lb.'), findsOneWidget);
      expect(find.text('Enter your height.'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.type(find.byType(TextField).first, '154');
      await app.type(find.byType(TextField).last, '170');
      await app.tap('Save');
      expect(app.repo.saved?['weight_kg'], closeTo(70, 0.001));
      expect(app.repo.saved?['height_cm'], 170);
      await app.close();
    });

    testWidgets('Change mobile', (tester) async {
      final app = await _open(
        tester,
        const ChangeMobileScreen(),
        profile: {'phone': '+919876543210'},
      );
      final phone = _field('98765 11111');
      expect(find.byType(PocketOtpBoxes), findsNothing);
      await app.type(phone, '4561237891');
      await app.tap('Send OTP');
      expect(
        find.text('Mobile number must start with 6, 7, 8 or 9.'),
        findsOneWidget,
      );
      await app.type(phone, '9876543210');
      expect(
        find.text('This is already your mobile number.'),
        findsOneWidget,
      );
      expect(app.calls, isEmpty);

      await app.type(phone, '9876511111');
      await app.tap('Send OTP');
      expect(app.calls, ['phone 9876511111']);
      await app.type(_otp, '123');
      await app.tap('Verify and save');
      expect(find.text('Enter the 6-digit OTP.'), findsOneWidget);
      expect(app.calls, hasLength(1));

      // Another number needs another OTP.
      await app.type(phone, '9876522222');
      expect(find.byType(PocketOtpBoxes), findsNothing);
      await app.tap('Send OTP');
      await app.type(_otp, '123456');
      await app.tap('Verify and save');
      expect(app.calls.skip(1), [
        'phone 9876522222',
        'phone-verify 9876522222 123456',
      ]);
      await app.close();
    });

    testWidgets('Email', (tester) async {
      final app = await _open(tester, const EmailEditScreen());
      await app.tap('Send verification');
      expect(find.text('Enter your email.'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.type(_field('you@email.com'), 'a@b.com');
      await app.tap('Send verification');
      await app.tap('Verify and save');
      expect(find.text('Enter the 6-digit OTP.'), findsOneWidget);
      await app.type(_otp, '123456');
      await app.tap('Verify and save');
      expect(app.calls, ['email a@b.com', 'email-verify a@b.com 123456']);
      await app.close();
    });

    testWidgets('Delete account', (tester) async {
      final app = await _open(
        tester,
        const SettingsScreen(),
        profile: {'phone': '9876543210'},
        size: const Size(400, 2600),
      );
      app.api.fail = true;
      await app.tap('Delete account');
      await app.tap('Delete account');
      expect(find.text('Server says no.'), findsOneWidget);
      expect(find.text('Confirm with OTP'), findsNothing);

      app.api.fail = false;
      await tester.pump(const Duration(seconds: 6));
      await app.tap('Delete account');
      await app.tap('Delete account');
      await app.type(_otp, '12');
      await app.tap('Delete account');
      expect(find.text('Enter the 6-digit OTP.'), findsOneWidget);
      expect(app.calls.where((c) => c.startsWith('delete')), isEmpty);
      await app.type(_otp, '123456');
      await app.tap('Delete account');
      expect(app.calls, containsAllInOrder(['delete 123456', 'sign-out']));
      await app.close();
    });
  });

  group('missing or late data', () {
    const body = ProfileGate(
      title: 'My Body',
      needsPrefs: true,
      child: MyBodyScreen(),
    );
    const saved = {'height_cm': 170, 'weight_kg': 70};

    testWidgets('My Body without weight or height shows a dash', (
      tester,
    ) async {
      for (final profile in <Map<String, dynamic>>[
        const {},
        const {'weight_kg': null, 'height_cm': null},
        const {'weight_kg': 70, 'height_cm': null},
        const {'weight_kg': null, 'height_cm': 170},
        const {'weight_kg': 0, 'height_cm': 0},
      ]) {
        final app = await _open(tester, body, profile: {'member': profile});
        expect(find.text('–'), findsOneWidget, reason: '$profile');
        expect(find.textContaining('null'), findsNothing);
        await app.close();
      }
    });

    testWidgets('a late profile still fills My Body', (tester) async {
      final wait = Completer<void>();
      final app = await _open(
        tester,
        body,
        profile: saved,
        load: () => wait.future,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(MyBodyScreen), findsNothing);
      wait.complete();
      await app.settle();
      expect(find.text('24.2'), findsOneWidget);
      expect(find.widgetWithText(TextField, '70'), findsOneWidget);
      await app.close();
    });

    testWidgets('Retry after a failed load, and typing survives a refresh', (
      tester,
    ) async {
      var fail = true;
      final app = await _open(
        tester,
        body,
        profile: saved,
        load: () async {
          if (fail) throw ApiFailure('No connection.');
        },
      );
      expect(find.text('No connection.'), findsOneWidget);
      await app.tap('Retry');
      expect(find.text('No connection.'), findsOneWidget);
      fail = false;
      await app.tap('Retry');
      expect(find.text('24.2'), findsOneWidget);

      await app.type(find.byType(TextField).first, '80');
      for (final next in [false, true]) {
        fail = next;
        await app.container.read(memberDashboardProvider.notifier).refresh();
        await app.settle();
        expect(find.widgetWithText(TextField, '80'), findsOneWidget);
      }
      await app.close();
    });

    testWidgets('changing kg / lb keeps the BMI and the saved weight', (
      tester,
    ) async {
      var app = await _open(tester, body, profile: saved);
      await app.tap('lb');
      expect(find.widgetWithText(TextField, '154'), findsOneWidget);
      expect(find.text('24.2'), findsOneWidget);
      await app.tap('lb');
      expect(find.widgetWithText(TextField, '154'), findsOneWidget);
      await app.tap('Save');
      expect(app.repo.saved?['weight_kg'], 70);
      await app.close();

      app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.body, _complete()),
      );
      await app.tap('lb');
      expect(find.widgetWithText(TextField, '154'), findsOneWidget);
      expect(find.text('24.2'), findsOneWidget);
      expect(app.draft.toPayload().weightKg, closeTo(70, 0.001));
      await app.tap('kg');
      expect(find.widgetWithText(TextField, '70'), findsOneWidget);
      await app.close();
    });

    testWidgets('signup starts without a made-up weight and height', (
      tester,
    ) async {
      final app = await _open(
        tester,
        const SignupFlowScreen(),
        draft: _at(SignupStepId.body),
      );
      expect(find.text('–'), findsOneWidget);
      expect(find.widgetWithText(TextField, '70'), findsNothing);
      await app.tap('Next');
      expect(find.text('Enter your weight.'), findsOneWidget);
      expect(find.text('Enter your height.'), findsOneWidget);
      expect(app.draft.current, SignupStepId.body);
      await app.close();
    });

    testWidgets('a missing gender is not saved as Male', (tester) async {
      var app = await _open(tester, const GenderEditScreen());
      await app.tap('Save');
      expect(find.text('Choose a gender.'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.tap('Female');
      expect(find.text('Choose a gender.'), findsNothing);
      await app.tap('Save');
      expect(app.repo.saved, {'gender': 'female'});
      await app.close();

      app = await _open(
        tester,
        const GenderEditScreen(),
        profile: {'gender': 'prefer_not_to_say'},
      );
      await app.tap('Save');
      expect(app.repo.saved, {'gender': 'prefer_not'});
      await app.close();
    });
  });

  group('body weight', () {
    testWidgets('popup stays open until the weight is saved', (tester) async {
      late _App app;
      app = await _open(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showBodyWeightSheet(
                context,
                title: 'Quick weight check',
                action: 'Update',
                onSave: (kg) => app.repo.updateProfile({'weight_kg': kg}),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await app.tap('open');
      await app.tap('Update');
      expect(find.text('Enter your weight.'), findsOneWidget);
      await app.type(find.byType(TextField), '19');
      expect(find.text('Enter a weight from 20 to 300 kg.'), findsOneWidget);
      expect(app.calls, isEmpty);

      await app.type(find.byType(TextField), '70.5');
      app.api.fail = true;
      await app.tap('Update');
      expect(find.text('Server says no.'), findsOneWidget);
      expect(find.text('Quick weight check'), findsOneWidget);
      app.api.fail = false;
      await app.tap('Update');
      expect(app.repo.saved, {'weight_kg': 70.5});
      expect(find.text('Quick weight check'), findsNothing);
      await app.close();
    });

    testWidgets('after a workout: Update checks, Same as before does not', (
      tester,
    ) async {
      final app = await _open(tester, const WorkoutWeightScreen());
      await app.type(find.byType(TextField), '301');
      await app.tap('Update');
      expect(find.text('Enter a weight from 20 to 300 kg.'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.tap('Same as before');
      expect(find.text('/app/home'), findsOneWidget);
      expect(app.calls, isEmpty);
      await app.close();
    });
  });

  group('workout sets', () {
    Future<_App> log(
      WidgetTester tester, {
      Object reps = 20,
      Map<String, dynamic> profile = const {},
    }) async {
      final app = await _open(tester, const Scaffold(), profile: profile);
      app.repo.reps = reps;
      await app.container.read(workoutSessionProvider.notifier).bootstrap();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app.container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const WorkoutLogScreen(),
          ),
        ),
      );
      await app.settle();
      return app;
    }

    testWidgets('Done needs reps and a possible weight', (tester) async {
      final app = await log(tester);
      int done() => app.container
          .read(workoutSessionProvider)
          .session!
          .byExerciseId
          .values
          .expand((e) => e.sets)
          .where((s) => s.status.name == 'done')
          .length;

      await app.type(find.byType(TextField).at(0), '0');
      await app.type(find.byType(TextField).at(1), '501');
      await tester.ensureVisible(find.byIcon(Icons.check).first);
      await tester.tap(find.byIcon(Icons.check).first);
      await app.settle();
      expect(find.text('Enter reps from 1 to 999.'), findsOneWidget);
      expect(find.text('Enter a weight up to 500 kg.'), findsOneWidget);
      expect(done(), 0);

      // A decimal weight can be typed one key at a time.
      await app.type(find.byType(TextField).at(1), '12.');
      expect(find.widgetWithText(TextField, '12.'), findsOneWidget);
      await app.type(find.byType(TextField).at(1), '12.5');
      await app.type(find.byType(TextField).at(0), '8');
      expect(find.text('Enter reps from 1 to 999.'), findsNothing);
      await tester.tap(find.byIcon(Icons.check).first);
      await app.settle();
      expect(done(), 1);
      expect(app.repo.logged.single, containsPair('weight_kg', 12.5));
      expect(app.repo.logged.single, containsPair('reps', 8));
      await app.close();
    });

    testWidgets('live kcal follow the member weight', (tester) async {
      for (final (kg, kcal) in [(50, 44), (90, 79), (null, 61)]) {
        final app = await log(tester, profile: {'weight_kg': kg});
        expect(
          find.text('≈ $kcal kcal this move'),
          findsOneWidget,
          reason: '$kg kg',
        );
        await app.close();
      }
    });

    testWidgets('a planned range is accepted as it is', (tester) async {
      final app = await log(tester, reps: '10-12');
      expect(find.widgetWithText(TextField, '10-12'), findsNWidgets(2));
      await tester.ensureVisible(find.byIcon(Icons.check).first);
      await tester.tap(find.byIcon(Icons.check).first);
      await app.settle();
      expect(find.text('Enter reps from 1 to 999.'), findsNothing);
      expect(app.repo.logged, hasLength(1));
      await app.close();
    });
  });

  testWidgets('My Voice needs a topic and a real message', (tester) async {
    final app = await _open(tester, const MyVoiceScreen());
    await app.type(_field('Describe the issue'), '   ');
    await app.tap('Submit');
    expect(find.text('Pick a topic.'), findsOneWidget);
    expect(find.text('Enter your message.'), findsOneWidget);
    expect(app.calls, isEmpty);
    await app.close();
  });

  testWidgets('offer code: empty Apply shows an error', (tester) async {
    final app = await _open(
      tester,
      const MembershipChangeScreen(preferCustom: false),
    );
    await app.tap('Apply');
    expect(find.text('Enter an offer code.'), findsOneWidget);
    expect(app.calls, isEmpty);
    await app.type(find.byType(TextField), 'POCKET 10!');
    expect(find.text('Enter an offer code.'), findsNothing);
    await app.tap('Apply');
    expect(app.calls, ['offer POCKET10']);
    await app.close();
  });

  testWidgets('first error scrolls into view with a red border', (
    tester,
  ) async {
    final app = await _open(
      tester,
      const AddressEditScreen(),
      profile: _india,
      size: const Size(360, 560),
    );
    await app.type(_field('12, MG Road'), '');
    await tester.drag(
      find.byType(Scrollable).first,
      const Offset(0, -600),
    );
    await app.settle();
    await app.tap('Save');
    final error = find.text('Enter your house / flat and street.');
    expect(error.hitTestable(), findsOneWidget);
    final border = Theme.of(
      tester.element(_field('12, MG Road')),
    ).inputDecorationTheme.errorBorder;
    expect(border?.borderSide.color, AppColors.danger);
    await app.close();
  });

  testWidgets('errors fit a small screen with large text', (tester) async {
    final minor = '${DateTime.now().year - 5}-01-01';
    final forms = <(Widget, String, SignupDraft?)>[
      (const LoginScreen(), 'Get OTP', null),
      (const LoginEmailScreen(), 'Get OTP', null),
      (
        const SignupFlowScreen(),
        'Next',
        _at(SignupStepId.about)..dateOfBirth = minor,
      ),
      (const SignupFlowScreen(), 'Next', _at(SignupStepId.address)),
      (
        const SignupFlowScreen(),
        'Next',
        _at(SignupStepId.body, SignupDraft(heightUnit: 'ft')),
      ),
      (const NameEditScreen(), 'Save', null),
      (const AddressEditScreen(), 'Save', null),
      (const MyBodyScreen(), 'Save', null),
      (const ChangeMobileScreen(), 'Send OTP', null),
      (const EmailEditScreen(), 'Send verification', null),
      (const MyVoiceScreen(), 'Submit', null),
    ];
    for (final (screen, button, draft) in forms) {
      final app = await _open(
        tester,
        screen,
        draft: draft,
        size: const Size(320, 640),
        textScale: 1.5,
      );
      expect(tester.takeException(), isNull, reason: '$screen before');
      await app.tap(button);
      expect(tester.takeException(), isNull, reason: '$screen with errors');
      expect(app.calls, isEmpty, reason: '$screen');
      await app.close();
    }
  });
}
