import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/features/home/presentation/member_data_controller.dart';
import 'package:pocket_app/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

const _reported = 'shjwbd, shebeb, usjweb, 461949, shhweveb, India';

Future<void> _pump(
  WidgetTester tester, {
  required String address,
  String name = 'Rahul Sharma',
  double width = 360,
  double scale = 1,
}) async {
  // Tall, so every row is built.
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        memberDashboardProvider.overrideWith(
          () => _FakeDashboard({
            'display_name': name,
            'phone': '1234567891',
            'gender': 'male',
            'date_of_birth': '2004-08-05',
            'weight_kg': 90,
            'height_cm': 190,
            'address_line': address,
          }),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(fontFamily: 'Outfit'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const SettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListTile));

void _expectRowFits(WidgetTester tester, String title, double scale) {
  expect(tester.takeException(), isNull);
  // One line of the 16 px title.
  expect(tester.getSize(find.text(title)).height, lessThan(30 * scale));
  final row = tester.getRect(_row(title));
  final arrow = tester.getRect(
    find.descendant(of: _row(title), matching: find.textContaining('›')),
  );
  expect(arrow.right, lessThanOrEqualTo(row.right));
  expect(arrow.height, lessThan(30 * scale));
}

void main() {
  setUpAll(() async {
    final outfit = await File('assets/fonts/Outfit-Variable.ttf').readAsBytes();
    await (FontLoader('Outfit')
          ..addFont(Future.value(ByteData.sublistView(outfit))))
        .load();
  });

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('long address fits at $width px, text $scale', (tester) async {
        for (final address in [
          _reported,
          '12 MG Road Shivajinagar '.padRight(240, 'Maharashtra '),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await _pump(tester, address: address, width: width, scale: scale);
          _expectRowFits(tester, 'Address', scale);
          expect(find.text(address), findsOneWidget);
        }
      });

      testWidgets('long name fits at $width px, text $scale', (tester) async {
        await _pump(
          tester,
          address: '',
          name: 'Venkatanarasimharajuvaripeta Subrahmanyam Chandrasekhar',
          width: width,
          scale: scale,
        );
        _expectRowFits(tester, 'Name', scale);
      });
    }
  }

  testWidgets('no address still says Required', (tester) async {
    await _pump(tester, address: '');
    expect(
      find.descendant(
        of: _row('Address'),
        matching: find.textContaining('Required'),
      ),
      findsNWidgets(2),
    );
  });

  testWidgets('short values are not cut on a 360 px phone', (tester) async {
    await _pump(tester, address: _reported);
    for (final value in ['Verified', 'Male', '5 Aug 2004', '90 kg · 190 cm']) {
      final finder = find.textContaining(RegExp('^${RegExp.escape(value)}( ›)?\$'));
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: finder.first, matching: find.byType(RichText)),
      );
      expect(text.didExceedMaxLines, isFalse, reason: value);
      expect(text.size.height, lessThan(30), reason: value);
    }
  });
}
