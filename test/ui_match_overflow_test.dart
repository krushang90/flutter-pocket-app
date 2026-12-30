import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/core/theme/app_colors.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/workout/presentation/workout_nav.dart';

void main() {
  const smallPhone = Size(320, 568);

  Future<void> pumpSmall(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = smallPhone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(child);
    await tester.pump();
  }

  testWidgets('shared mockup widgets fit a small phone', (tester) async {
    await pumpSmall(
      tester,
      MaterialApp(
        home: Scaffold(
          backgroundColor: AppColors.canvasGrey,
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const PocketNavHeader(title: 'Rest'),
              const SizedBox(height: 12),
              const PocketHeroCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PocketHeroPill(label: 'TODAY'),
                    SizedBox(height: 8),
                    PocketHeroPill(muted: true, label: 'Rest 60s'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              PocketSquareButton(
                icon: Icons.chevron_left,
                onTap: () {},
              ),
              const SizedBox(height: 12),
              const PocketSurfaceCard(child: Text('Log Sets')),
              const SizedBox(height: 12),
              const PocketMinutesRing(minutes: 45),
              const SizedBox(height: 12),
              PocketGradientButton(
                onPressed: () {},
                child: const Text('Skip rest'),
              ),
              const SizedBox(height: 12),
              PocketPrimaryButton(
                label: 'Start workout',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Rest'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('Skip rest'), findsOneWidget);
  });

  testWidgets('Rest screen fits a small phone without overflow', (tester) async {
    await pumpSmall(
      tester,
      const ProviderScope(
        child: MaterialApp(
          home: WorkoutRestScreen(),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Rest'), findsOneWidget);
    expect(find.text('REST TIMER'), findsOneWidget);
    expect(find.text('Skip rest'), findsOneWidget);
    expect(find.text('REMAINING'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
