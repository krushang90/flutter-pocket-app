import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/profile/height_units.dart';
import 'package:pocket_app/features/address/data/places_provider.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';
import 'package:pocket_app/features/catalog/data/catalog_repository.dart';
import 'package:pocket_app/features/equipment/data/home_equipment_catalog.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/onboarding/domain/signup_draft.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_controller.dart';
import 'package:pocket_app/features/onboarding/presentation/signup_flow_screen.dart';
import 'package:pocket_app/features/plan_setup/presentation/plan_flow_screens.dart';
import 'package:pocket_app/features/settings/presentation/settings_flow_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _equipment = [
  CatalogCategory(
    id: 'benches_bars_rack',
    label: 'Benches, Bars, Rack',
    items: [
      CatalogItem(id: 'r1', name: 'Squat Rack', categoryId: 'benches_bars_rack'),
    ],
  ),
  CatalogCategory(
    id: 'accessories',
    label: 'Accessories',
    items: [
      CatalogItem(id: 'a1', name: 'Foam Roller', categoryId: 'accessories'),
    ],
  ),
];

class _FakeCatalog implements CatalogRepository {
  const _FakeCatalog({this.apiConfigured = false});

  @override
  final bool apiConfigured;

  @override
  Future<List<CatalogCategory>> fetchEquipmentCategories() async => _equipment;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDashboard extends MemberDashboardController {
  _FakeDashboard(this.profile);

  final Map<String, dynamic> profile;

  @override
  Future<MemberDashboard> build() async => MemberDashboard(
        stats: const {},
        runtime: const {},
        exercises: const [],
        profile: profile,
        planDays: const [],
        todayDayIndex: 0,
        streak: 0,
        weekBars: const [],
      );
}

const _places = {
  'Maharashtra': ['Mumbai', 'Pune'],
  'Madhya Pradesh': ['Bhopal', 'Indore'],
};

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget screen, {
  SignupDraft? draft,
  Map<String, dynamic> profile = const {},
  bool catalog = false,
}) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    if (draft != null) 'pocket_signup_draft_v1': jsonEncode(draft.toJson()),
  });
  final container = ProviderContainer(
    overrides: [
      catalogRepositoryProvider
          .overrideWithValue(_FakeCatalog(apiConfigured: catalog)),
      placesProvider.overrideWith((ref, country) async => _places),
      memberDashboardProvider.overrideWith(() => _FakeDashboard(profile)),
    ],
  );
  addTearDown(container.dispose);
  container.listen(memberDashboardProvider, (_, _) {});
  container.listen(signupControllerProvider, (_, _) {});
  await tester.runAsync(() => container.read(memberDashboardProvider.future));
  await tester.pump();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('height', () {
    test('ft / in converts to cm and back', () {
      expect(cmFromFeetInches(5, 7), closeTo(170.18, 0.001));
      expect(feetInchesFromCm(182.5), (feet: 6, inches: 0));
      for (var total = 36; total <= 96; total++) {
        final cm = cmFromFeetInches((total ~/ 12).toDouble(), total % 12);
        expect(feetInchesFromCm(cm), (feet: total ~/ 12, inches: total % 12));
      }
    });

    test('BMI and payload use cm in feet mode', () {
      final draft = SignupDraft(
        heightUnit: 'ft',
        heightCm: cmFromFeetInches(5, 7),
        weightKg: 70,
      );
      expect(draft.bmi, closeTo(24.2, 0.05));
      expect(draft.toPayload().heightCm, closeTo(170.18, 0.001));
    });

    test('impossible heights are rejected', () {
      expect(isValidHeightCm(170), isTrue);
      expect(isValidHeightCm(5181.6), isFalse);
      expect(isValidHeightCm(20), isFalse);
    });

    testWidgets('signup shows the right BMI after picking feet', (tester) async {
      final draft = SignupDraft();
      draft.stepIndex = draft.steps.indexOf(SignupStepId.body);
      final container =
          await _pump(tester, const SignupFlowScreen(), draft: draft);
      expect(find.text('24.2'), findsOneWidget);

      await tester.tap(find.text('ft / in'));
      await tester.pumpAndSettle();
      expect(find.text('24.2'), findsOneWidget);
      expect(find.widgetWithText(TextField, '5'), findsOneWidget);
      expect(find.widgetWithText(TextField, '7'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, '5'), '6');
      await tester.pumpAndSettle();
      expect(
        container.read(signupControllerProvider).heightCm,
        closeTo(200.66, 0.001),
      );
      await tester.tap(find.text('cm'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '201'), findsOneWidget);
    });

    testWidgets('My Body converts instead of reading cm as feet', (tester) async {
      await _pump(
        tester,
        const MyBodyScreen(),
        profile: {'height_cm': 170, 'weight_kg': 70},
      );
      expect(find.text('24.2'), findsOneWidget);
      await tester.tap(find.text('ft / in'));
      await tester.pumpAndSettle();
      expect(find.text('24.2'), findsOneWidget);
      expect(find.widgetWithText(TextField, '5'), findsOneWidget);
    });
  });

  testWidgets('name does not regain focus after the DOB picker', (tester) async {
    final draft = SignupDraft();
    draft.stepIndex = draft.steps.indexOf(SignupStepId.about);
    final container =
        await _pump(tester, const SignupFlowScreen(), draft: draft);

    for (final button in ['Cancel', 'OK']) {
      await tester.tap(find.byType(TextField).first);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse, reason: button);
    }
    expect(container.read(signupControllerProvider).dateOfBirth, isNotEmpty);
  });

  group('add more equipment', () {
    setUp(() => EquipmentCatalogRegistry.replace(categories: _equipment));
    tearDown(EquipmentCatalogRegistry.clear);

    testWidgets('one tab row filters and keeps ticks', (tester) async {
      await _pump(tester, const AddEquipmentScreen(), catalog: true);
      expect(find.text('Equipment'), findsOneWidget);
      expect(find.text('Accessories'), findsOneWidget);
      expect(find.text('Cardio'), findsNothing);
      expect(find.text('Squat Rack'), findsOneWidget);
      expect(find.text('Foam Roller'), findsNothing);

      await tester.tap(find.text('Squat Rack'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check), findsOneWidget);

      await tester.tap(find.text('Accessories'));
      await tester.pumpAndSettle();
      expect(find.text('Squat Rack'), findsNothing);
      expect(find.text('Foam Roller'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);

      // Search covers both groups, whichever tab is open.
      await tester.enterText(find.byType(TextField), 'squat');
      await tester.pumpAndSettle();
      expect(find.text('Squat Rack'), findsOneWidget);

      await tester.tap(find.text('Equipment'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('can open on Accessories', (tester) async {
      await _pump(
        tester,
        const AddEquipmentScreen(startOnAccessories: true),
        catalog: true,
      );
      expect(find.text('Foam Roller'), findsOneWidget);
      expect(find.text('Squat Rack'), findsNothing);
    });
  });

  group('address', () {
    testWidgets('state and city depend on their parent', (tester) async {
      final draft = SignupDraft();
      draft.stepIndex = draft.steps.indexOf(SignupStepId.address);
      final container =
          await _pump(tester, const SignupFlowScreen(), draft: draft);
      SignupDraft now() => container.read(signupControllerProvider);

      // City is disabled until a state is chosen.
      await tester.tap(find.text('Select state first'));
      await tester.pumpAndSettle();
      expect(find.text('Search'), findsNothing);

      await tester.tap(find.text('Select state'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maharashtra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select city'));
      await tester.pumpAndSettle();
      expect(find.text('Bhopal'), findsNothing);
      await tester.tap(find.text('Pune'));
      await tester.pumpAndSettle();
      expect((now().stateName, now().city), ('Maharashtra', 'Pune'));

      // A new state clears the city.
      await tester.tap(find.text('Maharashtra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Madhya Pradesh'));
      await tester.pumpAndSettle();
      expect((now().stateName, now().city), ('Madhya Pradesh', ''));

      // A city that is not in the list can be typed.
      await tester.tap(find.text('Select city'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Chhoti, Gaon');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not in the list? Use "Chhoti Gaon"'));
      await tester.pumpAndSettle();
      expect(now().city, 'Chhoti Gaon');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a new country clears state and city', (tester) async {
      final draft = SignupDraft(
        country: 'Nepal',
        stateName: 'Bagmati',
        city: 'Kathmandu',
      );
      draft.stepIndex = draft.steps.indexOf(SignupStepId.address);
      final container =
          await _pump(tester, const SignupFlowScreen(), draft: draft);
      await tester.tap(find.text('Nepal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('India'));
      await tester.pumpAndSettle();
      final now = container.read(signupControllerProvider);
      expect((now.country, now.stateName, now.city), ('India', '', ''));
    });

    testWidgets('Settings reads an older address', (tester) async {
      await _pump(
        tester,
        const AddressEditScreen(),
        profile: {
          'city': '12 MG Road, Kothrud, Pune, Maharashtra, 411005, India',
          'address_country': 'India',
        },
      );
      expect(find.text('Maharashtra'), findsOneWidget);
      expect(find.text('Pune'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Kothrud'), findsOneWidget);
    });

    test('a joined line with state reads back the same', () {
      final line = joinAddressLine(
        buildingName: '12, MG Road',
        area: 'Shivajinagar',
        city: 'Pune',
        postalCode: '411005',
        state: 'Maharashtra',
        country: 'India',
      );
      final parsed = parseSavedAddress(city: line);
      expect(parsed.building, '12, MG Road');
      expect(parsed.area, 'Shivajinagar');
      expect(parsed.city, 'Pune');
      expect(parsed.postalCode, '411005');
      expect(parsed.state, 'Maharashtra');
      expect(parsed.country, 'India');
    });

    test('a line without state leaves the state empty', () {
      final parsed = parseSavedAddress(
        city: '12 MG Road, Shivajinagar, Pune, 411005, India',
        knownStates: _places.keys,
      );
      expect(parsed.city, 'Pune');
      expect(parsed.state, isEmpty);
    });

    test('every bundled country has states and cities', () {
      final files = Directory('assets/places')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList();
      expect(files, hasLength(15));
      for (final file in files) {
        final data =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        expect(data, isNotEmpty, reason: file.path);
        expect(data.values.any((c) => (c as List).isNotEmpty), isTrue);
      }
      final india = jsonDecode(
        File('assets/places/IN.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(india['Maharashtra'], contains('Pune'));
    });
  });
}
