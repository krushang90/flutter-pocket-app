import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pocket_app/features/plan_setup/data/custom_plan_draft_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('save load and clear round-trip', () async {
    final store = CustomPlanDraftStore();
    const area = 'upper_body';
    await store.save(
      area: area,
      planName: 'Upper Body',
      days: 4,
      picks: {
        1: {'Chest'},
        2: {'Back'},
      },
    );
    final loaded = await store.load(area);
    expect(loaded, isNotNull);
    expect(loaded!['name'], 'Upper Body');
    expect(loaded['days'], 4);
    final picks = CustomPlanDraftStore.picksFromDraft(loaded);
    expect(picks[1], {'Chest'});
    expect(picks[2], {'Back'});

    await store.clear(area);
    expect(await store.load(area), isNull);
  });

  test('snapshot ignores days outside range', () {
    expect(
      CustomPlanDraftStore.snapshot(
        days: 3,
        picks: {1: {'Chest'}, 4: {'Legs'}},
      ),
      '3;1:Chest',
    );
  });

  test('areaFromPlanName maps labels', () {
    expect(CustomPlanDraftStore.areaFromPlanName('Upper Body'), 'upper_body');
    expect(CustomPlanDraftStore.areaFromPlanName('Lower Body'), 'lower_body');
    expect(CustomPlanDraftStore.areaFromPlanName('Full Body'), 'full_body');
  });
}