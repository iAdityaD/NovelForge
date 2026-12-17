import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/demo/web_samples.dart';
import '../data/repositories/library_repository.dart';
import '../engine_host/library_update_checker.dart';
import '../features/browser/state/tabs_controller.dart';
import '../ui/components/brand_mark.dart';
import '../ui/theme/tokens.dart';

/// One destination of the app shell.
class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon, this.tooltip);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String tooltip;
}

const _destinations = [
  _Destination(
    'Library',
    Icons.collections_bookmark_outlined,
    Icons.collections_bookmark_rounded,
    'Your saved series',
  ),
  _Destination(
    'Updates',
    Icons.new_releases_outlined,
    Icons.new_releases_rounded,
    'New chapters of the series you track',
  ),
  _Destination(
    'Browse',
    Icons.travel_explore_outlined,
    Icons.travel_explore_rounded,
    'Browse sites with the ad-blocker and reader mode',
  ),
  _Destination(
    'History',
    Icons.history_outlined,
    Icons.history_rounded,
    'What you read and visited',
  ),
  _Destination(
    'More',
    Icons.more_horiz_rounded,
    Icons.more_horiz_rounded,
    'Settings and tools',
  ),
];

const _browseIndex = 2;
const _updatesIndex = 1;

/// Width from which the shell shows a side rail instead of a bottom bar,
/// and from which the rail shows its labels beside the icons.
abstract final class ShellBreakpoints {
  static const double rail = 600;
  static const double extendedRail = 1200;
}

/// The app's frame: a bottom navigation bar on phones and a side rail on
/// tablets and desktops (UI_UX.md, Navigation map; DECISIONS.md D32). Each
/// destination keeps its own back stack. While a web page fills the
/// Browse destination on a phone, the bar steps aside so the page gets
/// the whole screen; the page header's home button brings it back.
class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  void _select(int index) {
    // Tapping the open destination again returns to its first screen.
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    // The web preview starts with sample titles so every screen has
    // something to show (D32).
    if (kIsWeb) ref.watch(webSamplesProvider);
    // The app checks tracked series for new chapters on start when the
    // last check is older than the chosen interval.
    if (!kIsWeb) ref.watch(startupUpdateCheckProvider);
    final unread = ref.watch(
      libraryUpdatesProvider.select(
        (updates) =>
            updates.value?.where((update) => update.isUnread).length ?? 0,
      ),
    );
    final showingPage =
        shell.currentIndex == _browseIndex &&
        ref.watch(
          tabsControllerProvider.select(
            (state) => !(state.activeTab?.isStartPage ?? true),
          ),
        );

    Widget icon(int index, {required bool selected}) {
      final destination = _destinations[index];
      final glyph = Icon(
        selected ? destination.selectedIcon : destination.icon,
      );
      if (index != _updatesIndex || unread == 0) return glyph;
      return Badge.count(count: unread, child: glyph);
    }

    if (width >= ShellBreakpoints.rail) {
      final extended = width >= ShellBreakpoints.extendedRail;
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: extended,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _select,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: Spacing.md),
                child: extended
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BrandMark(size: 36),
                          SizedBox(width: Spacing.md),
                          Wordmark(fontSize: 20),
                        ],
                      )
                    : const BrandMark(size: 36),
              ),
              destinations: [
                for (var i = 0; i < _destinations.length; i++)
                  NavigationRailDestination(
                    icon: Tooltip(
                      message: _destinations[i].tooltip,
                      child: icon(i, selected: false),
                    ),
                    selectedIcon: icon(i, selected: true),
                    label: Text(_destinations[i].label),
                  ),
              ],
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outlineVariant
                  .withValues(alpha: 0.6),
            ),
            Expanded(child: shell),
          ],
        ),
      );
    }

    return Scaffold(
      body: shell,
      bottomNavigationBar: AnimatedSize(
        duration: Motion.of(context, Motion.medium),
        curve: Motion.standard,
        alignment: Alignment.topCenter,
        child: showingPage
            ? const SizedBox(width: double.infinity)
            : NavigationBar(
                selectedIndex: shell.currentIndex,
                onDestinationSelected: _select,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                destinations: [
                  for (var i = 0; i < _destinations.length; i++)
                    NavigationDestination(
                      icon: icon(i, selected: false),
                      selectedIcon: icon(i, selected: true),
                      label: _destinations[i].label,
                      tooltip: _destinations[i].tooltip,
                    ),
                ],
              ),
      ),
    );
  }
}
