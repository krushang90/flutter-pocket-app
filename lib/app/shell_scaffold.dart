import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../core/widgets/pocket_canvas.dart';
import 'module_registry.dart';
import 'tab_activation.dart';

class ShellScaffold extends StatelessWidget {
  const ShellScaffold({
    super.key,
    required this.navigationShell,
    required this.tabs,
  });

  final StatefulNavigationShell navigationShell;
  final List<ModuleTab> tabs;

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('No modules enabled')),
      );
    }

    final index = navigationShell.currentIndex.clamp(0, tabs.length - 1);
    final currentPath = tabs[index].path;

    return TabShellScope(
      currentPath: currentPath,
      child: Scaffold(
        backgroundColor: AppColors.canvasGrey,
        body: navigationShell,
        bottomNavigationBar: PocketShellTabs(
          selectedIndex: index,
          tabs: tabs,
          onSelected: (i) => navigationShell.goBranch(i),
        ),
      ),
    );
  }
}

class PocketShellTabs extends StatelessWidget {
  const PocketShellTabs({
    super.key,
    required this.selectedIndex,
    required this.tabs,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<ModuleTab> tabs;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.canvasGrey,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onSelected(i),
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: i == selectedIndex
                            ? AppColors.peach
                            : AppColors.transparent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            i < PocketMemberTabs.icons.length
                                ? PocketMemberTabs.icons[i]
                                : tabs[i].icon,
                            color: i == selectedIndex
                                ? AppColors.orange
                                : AppColors.navy,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tabs[i].label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == selectedIndex
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: i == selectedIndex
                                  ? AppColors.orange
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
