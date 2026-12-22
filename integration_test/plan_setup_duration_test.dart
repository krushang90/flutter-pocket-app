import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/plan_setup/data/home_profile_options.dart';

/// Device/emulator: `flutter test integration_test/plan_setup_duration_test.dart`
///
/// Full UI walk (login → Plan tab → Plan Setup) is documented under
/// `docs/qa/plan-setup/README.md` with screenshot names.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('Plan Setup uses fixed 45–120 minute chips', () {
    final chips = planSetupDurationChips();
    expect(chips, kPlanSetupDurationMinutes);
    expect(chips, [45, 60, 75, 90, 120]);
  });

  test('API catalog extras (15/20/30) are not part of Plan Setup chips', () {
    expect(planSetupDurationChips().contains(15), isFalse);
    expect(planSetupDurationChips().contains(30), isFalse);
  });
}