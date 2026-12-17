import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'module_flags.dart';

typedef ModuleRoutesBuilder = List<RouteBase> Function();

class AppModule {
  const AppModule({
    required this.id,
    required this.enabled,
    this.tab,
    this.routes = const [],
  });

  final String id;
  final bool enabled;
  final ModuleTab? tab;
  final List<RouteBase> routes;
}

class ModuleTab {
  const ModuleTab({
    required this.path,
    required this.label,
    required this.icon,
    required this.builder,
  });

  final String path;
  final String label;
  final IconData icon;
  final WidgetBuilder builder;
}

/// Central registry — add/remove modules here (+ ModuleFlags).
class ModuleRegistry {
  ModuleRegistry(this._modules);

  final List<AppModule> _modules;

  List<AppModule> get enabledModules =>
      _modules.where((m) => m.enabled).toList(growable: false);

  List<ModuleTab> get tabs => enabledModules
      .map((m) => m.tab)
      .whereType<ModuleTab>()
      .toList(growable: false);

  List<RouteBase> get featureRoutes =>
      enabledModules.expand((m) => m.routes).toList(growable: false);
}

/// Pocket 0.6.48 shell: Home | Workout | Plan Setup | Settings.
ModuleRegistry buildDefaultRegistry({
  required WidgetBuilder homeTab,
  required WidgetBuilder workoutTab,
  required WidgetBuilder planSetupTab,
  required WidgetBuilder settingsTab,
}) {
  return ModuleRegistry([
    AppModule(
      id: 'auth',
      enabled: ModuleFlags.auth,
      routes: const [],
    ),
    AppModule(
      id: 'home',
      enabled: ModuleFlags.home,
      tab: ModuleTab(
        path: '/app/home',
        label: 'Home',
        icon: Icons.home_outlined,
        builder: homeTab,
      ),
    ),
    AppModule(
      id: 'workout',
      enabled: ModuleFlags.workout,
      tab: ModuleTab(
        path: '/app/workout',
        label: 'Workout',
        icon: Icons.fitness_center,
        builder: workoutTab,
      ),
    ),
    AppModule(
      id: 'plan_setup',
      enabled: ModuleFlags.planSetup,
      tab: ModuleTab(
        path: '/app/plan-setup',
        label: 'Plan Setup',
        icon: Icons.tune,
        builder: planSetupTab,
      ),
    ),
    AppModule(
      id: 'settings',
      enabled: ModuleFlags.settings,
      tab: ModuleTab(
        path: '/app/settings',
        label: 'Settings',
        icon: Icons.wb_sunny_outlined,
        builder: settingsTab,
      ),
    ),
  ]);
}
