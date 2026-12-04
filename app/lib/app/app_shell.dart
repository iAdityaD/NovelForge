import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/browser/state/tabs_controller.dart';
import '../ui/theme/app_theme.dart';

/// Scaffold with the bottom navigation bar. v1 ships Browse, History and
/// More; Library joins in v2 (UI_UX.md, navigation map).
class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    // Tapping the active tab returns to the root of its stack.
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // While a private tab is on screen the whole chrome turns plum.
    final privateOnScreen =
        navigationShell.currentIndex == 0 &&
        (ref.watch(
              tabsControllerProvider.select(
                (state) => state.activeTab?.isPrivate,
              ),
            ) ??
            false);
    final navigationBar = NavigationBar(
      selectedIndex: navigationShell.currentIndex,
      onDestinationSelected: _onDestinationSelected,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore_rounded),
          label: 'Browse',
        ),
        NavigationDestination(
          icon: Icon(Icons.history_rounded),
          selectedIcon: Icon(Icons.history_rounded),
          label: 'History',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded),
          label: 'More',
        ),
      ],
    );
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: privateOnScreen
          ? Theme(data: AppTheme.private(), child: navigationBar)
          : navigationBar,
    );
  }
}
