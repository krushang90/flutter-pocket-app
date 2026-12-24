import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';

/// Device/emulator: `flutter test integration_test/plan_setup_duration_test.dart`
///
/// Full UI walk (login → Plan tab → Plan Setup) is documented under
/// `docs/qa/plan-setup/README.md` with screenshot names.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('Plan Setup chips come from catalog minutes at or above the minimum', () {
    final chips = planSetupDurationChips(
      presets: const [15, 20, 30, 45, 60, 75, 90, 120],
      goal: 'Fat Loss',
      experience: 'intermediate',
      trainPlace: 'gym',
      hasStrengthEquipment: true,
    );
    expect(chips.contains(15), isFalse);
    expect(chips.contains(30), isTrue);
    expect(chips.contains(120), isTrue);
  });

  test('Stay Fit beginner chips hide 30 because the minimum is 40', () {
    expect(
      planSetupDurationChips(
        goal: 'Stay Fit',
        experience: 'beginner',
        trainPlace: 'gym',
        hasStrengthEquipment: true,
      ).contains(30),
      isFalse,
    );
  });
}