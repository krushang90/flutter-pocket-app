import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/core/widgets/pocket_canvas.dart';
import 'package:pocket_app/features/plan_setup/data/home_profile_options.dart';

void main() {
  test('planSetupDurationChips includes 30 when the plan minimum allows it', () {
    final fatLoss = planSetupDurationChips(
      goal: 'Fat Loss',
      experience: 'intermediate',
      trainPlace: 'gym',
      hasStrengthEquipment: true,
    );
    expect(fatLoss.contains(30), isTrue);
    expect(fatLoss.contains(15), isFalse);
    final stayFit = planSetupDurationChips(
      goal: 'Stay Fit',
      experience: 'beginner',
      trainPlace: 'gym',
      hasStrengthEquipment: true,
    );
    expect(stayFit.contains(30), isFalse);
    expect(stayFit.first, greaterThanOrEqualTo(40));
  });

  test('goal labels round-trip', () {
    expect(goalApiFromLabel('Fat Loss'), 'fat_loss');
    expect(goalApiFromLabel('Stay Fit'), 'stay_fit');
    expect(goalApiFromLabel('Muscle Bldg.'), 'muscle_building');
    expect(goalLabelFromApi('fat_loss'), 'Fat Loss');
    expect(goalLabelFromApi('stay_fit'), 'Stay Fit');
    expect(goalLabelFromApi('muscle_building'), 'Muscle Bldg.');
  });

  test('snapPlanSetupDuration maps legacy Nest minutes into chips', () {
    expect(
      snapPlanSetupDuration(
        30,
        goal: 'Stay Fit',
        experience: 'intermediate',
        trainPlace: 'gym',
        hasStrengthEquipment: true,
      ),
      45,
    );
    expect(
      snapPlanSetupDuration(
        60,
        goal: 'Stay Fit',
        experience: 'intermediate',
        trainPlace: 'gym',
        hasStrengthEquipment: true,
      ),
      60,
    );
  });

  group('snap respects PDF minimum by goal', () {
    const gym = 'gym';
    const strength = true;

    test('fat_loss intermediate', () {
      final snapped = snapPlanSetupDuration(
        15,
        goal: 'Fat Loss',
        experience: 'intermediate',
        trainPlace: gym,
        hasStrengthEquipment: strength,
      );
      expect(snapped, 30);
      expect(kPlanSetupDurationMinutes.contains(snapped), isTrue);
    });

    test('muscle_building advanced', () {
      final snapped = snapPlanSetupDuration(
        30,
        goal: 'Muscle Bldg.',
        experience: 'advanced',
        trainPlace: gym,
        hasStrengthEquipment: strength,
      );
      expect(snapped, greaterThanOrEqualTo(45));
    });

    test('stay_fit beginner', () {
      final snapped = snapPlanSetupDuration(
        35,
        goal: 'Stay Fit',
        experience: 'beginner',
        trainPlace: gym,
        hasStrengthEquipment: strength,
      );
      expect(snapped, 45);
    });
  });
}