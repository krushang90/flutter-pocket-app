import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';

/// Provides the active bottom-tab path so branches can lazy-mount.
class TabShellScope extends InheritedWidget {
  const TabShellScope({
    super.key,
    required this.currentPath,
    required super.child,
  });

  final String currentPath;

  static TabShellScope? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<TabShellScope>();
  }

  @override
  bool updateShouldNotify(TabShellScope oldWidget) =>
      currentPath != oldWidget.currentPath;
}

/// Builds [child] only after this tab is selected at least once.
/// Keeps IndexedStack state for visited tabs without mounting heavy
/// providers (equipment, workout bootstrap) on first login.
class TabActivationGate extends StatefulWidget {
  const TabActivationGate({
    super.key,
    required this.tabPath,
    required this.child,
  });

  final String tabPath;
  final Widget child;

  @override
  State<TabActivationGate> createState() => _TabActivationGateState();
}

class _TabActivationGateState extends State<TabActivationGate> {
  var _activated = false;

  @override
  Widget build(BuildContext context) {
    final current = TabShellScope.of(context)?.currentPath;
    if (!_activated && current == widget.tabPath) {
      _activated = true;
    }
    if (!_activated) {
      return const ColoredBox(color: AppColors.transparent);
    }
    return widget.child;
  }
}
