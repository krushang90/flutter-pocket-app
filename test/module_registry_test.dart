import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_app/app/module_flags.dart';
import 'package:pocket_app/app/module_registry.dart';

void main() {
  Widget empty(_) => const SizedBox.shrink();

  test('default registry exposes four APK 0.6.48 tabs when flags on', () {
    final registry = buildDefaultRegistry(
      homeTab: empty,
      workoutTab: empty,
      planSetupTab: empty,
      settingsTab: empty,
    );
    expect(registry.tabs.map((t) => t.label).toList(), [
      'Home',
      'Workout',
      'Plan Setup',
      'Settings',
    ]);
  });

  test('disabled module flag drops that tab without throwing', () {
    final modules = [
      AppModule(
        id: 'home',
        enabled: ModuleFlags.home,
        tab: ModuleTab(
          path: '/app/home',
          label: 'Home',
          icon: Icons.home_outlined,
          builder: empty,
        ),
      ),
      AppModule(
        id: 'workout',
        enabled: false,
        tab: ModuleTab(
          path: '/app/workout',
          label: 'Workout',
          icon: Icons.fitness_center_outlined,
          builder: empty,
        ),
      ),
      AppModule(
        id: 'plan_setup',
        enabled: ModuleFlags.planSetup,
        tab: ModuleTab(
          path: '/app/plan-setup',
          label: 'Plan Setup',
          icon: Icons.tune_outlined,
          builder: empty,
        ),
      ),
      AppModule(
        id: 'settings',
        enabled: ModuleFlags.settings,
        tab: ModuleTab(
          path: '/app/settings',
          label: 'Settings',
          icon: Icons.settings_outlined,
          builder: empty,
        ),
      ),
    ];

    final registry = ModuleRegistry(modules);
    expect(registry.tabs.map((t) => t.label).toList(), [
      'Home',
      'Plan Setup',
      'Settings',
    ]);
    expect(registry.tabs.any((t) => t.label == 'Workout'), isFalse);
  });
}
