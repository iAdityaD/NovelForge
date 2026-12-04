import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../engine_host/engine_results.dart';
import '../../../engine_host/tab_engines.dart';
import '../../../ui/components/brand_mark.dart';
import '../../../ui/components/empty_state.dart';
import '../../../ui/components/site_avatar.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/components/undo_snack_bar.dart';
import '../../../ui/theme/app_theme.dart';
import '../../../ui/theme/tokens.dart';
import '../state/browser_tab.dart';
import '../state/tabs_controller.dart';
import '../state/web_view_registry.dart';

/// Full-screen tab grid with Normal and Private sections (UI_UX.md, Tab
/// switcher). Swipe or tap X to close, with Undo.
class TabSwitcherScreen extends ConsumerStatefulWidget {
  const TabSwitcherScreen({required this.showPrivate, super.key});

  final bool showPrivate;

  @override
  ConsumerState<TabSwitcherScreen> createState() => _TabSwitcherScreenState();
}

class _TabSwitcherScreenState extends ConsumerState<TabSwitcherScreen> {
  late bool _showPrivate = widget.showPrivate;

  TabsController get _tabs => ref.read(tabsControllerProvider.notifier);

  void _close(BrowserTab tab) {
    final closed = _tabs.closeTab(tab.id);
    if (closed == null) return;
    _releaseEngine(tab.id);
    unawaited(ref.read(webViewRegistryProvider).release(tab.id));
    showUndoSnackBar(
      context,
      message: 'Tab closed',
      onUndo: () => _tabs.restoreTab(closed),
    );
  }

  void _closeAll() {
    final closed = _tabs.closeAll(isPrivate: _showPrivate);
    final registry = ref.read(webViewRegistryProvider);
    for (final tab in closed) {
      _releaseEngine(tab.tab.id);
      unawaited(registry.release(tab.tab.id));
    }
    if (closed.isEmpty) return;
    showUndoSnackBar(
      context,
      message: '${closed.length} ${_showPrivate ? 'private ' : ''}tabs closed',
      onUndo: () => _tabs.restoreAll(closed),
    );
  }

  void _releaseEngine(String tabId) {
    ref.read(tabEnginesProvider).release(tabId);
    ref.read(engineResultsProvider.notifier).forget(tabId);
  }

  void _select(BrowserTab tab) {
    _tabs.selectTab(tab.id);
    Navigator.pop(context);
  }

  void _newTab() {
    _tabs.openTab(isPrivate: _showPrivate);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tabsControllerProvider);
    final tabs = _showPrivate ? state.privateTabs : state.normalTabs;
    // Private section uses the plum theme so it is never mistaken for normal.
    final theme = _showPrivate ? AppTheme.private() : Theme.of(context);

    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          title: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                label: Text('Tabs (${state.normalTabs.length})'),
              ),
              ButtonSegment(
                value: true,
                icon: const Icon(Icons.visibility_off_outlined, size: 18),
                label: Text('Private (${state.privateTabs.length})'),
              ),
            ],
            selected: {_showPrivate},
            onSelectionChanged: (selection) =>
                setState(() => _showPrivate = selection.first),
          ),
          actions: [
            PopupMenuButton<void>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert_rounded),
              itemBuilder: (context) => [
                PopupMenuItem(
                  enabled: tabs.isNotEmpty,
                  onTap: _closeAll,
                  child: Text(
                    _showPrivate ? 'Close all private tabs' : 'Close all tabs',
                  ),
                ),
              ],
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _newTab,
          icon: const Icon(Icons.add_rounded),
          label: Text(_showPrivate ? 'New private tab' : 'New tab'),
        ),
        body: tabs.isEmpty
            ? EmptyState(
                icon: _showPrivate
                    ? Icons.visibility_off_outlined
                    : Icons.tab_outlined,
                title: _showPrivate ? 'No private tabs' : 'No tabs',
                message: _showPrivate
                    ? 'Private tabs keep no history and are not restored.'
                    : null,
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  // Two columns on phones, more on tablets and landscape;
                  // cards grow with the text size so titles never clip.
                  final columns = (constraints.maxWidth / 220).floor().clamp(
                    2,
                    6,
                  );
                  final tileWidth =
                      (constraints.maxWidth -
                          2 * Spacing.md -
                          (columns - 1) * Spacing.md) /
                      columns;
                  final scaler = MediaQuery.textScalerOf(context);
                  final extra = (scaler.scale(14) - 14) * 5;
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.md,
                      Spacing.md,
                      Spacing.md,
                      96,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: Spacing.md,
                      crossAxisSpacing: Spacing.md,
                      mainAxisExtent: tileWidth / 0.78 + extra,
                    ),
                    itemCount: tabs.length,
                    itemBuilder: (context, index) {
                      final tab = tabs[index];
                      return Dismissible(
                        key: ValueKey(tab.id),
                        onDismissed: (_) => _close(tab),
                        child: _StaggeredEntrance(
                          index: index,
                          child: _TabCard(
                            tab: tab,
                            isActive: tab.id == state.activeTabId,
                            onTap: () => _select(tab),
                            onClose: () => _close(tab),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _TabCard extends StatelessWidget {
  const _TabCard({
    required this.tab,
    required this.isActive,
    required this.onTap,
    required this.onClose,
  });

  final BrowserTab tab;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final host = displayHost(tab.url);
    final title = tab.isStartPage
        ? 'New tab'
        : (tab.title.isEmpty ? host : tab.title);
    final dark = theme.brightness == Brightness.dark;
    final hue = hueForHost(host);
    final previewTop = tab.isStartPage
        ? colors.primaryContainer
        : HSLColor.fromAHSL(1, hue, 0.45, dark ? 0.2 : 0.88).toColor();
    final previewBottom = colors.surfaceContainerHigh;

    return Semantics(
      selected: isActive,
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.standard,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.card + 4),
          border: Border.all(
            color: isActive ? colors.primary : colors.outlineVariant,
            width: isActive ? 2.5 : 1,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Radii.card + 2),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.xs,
                    0,
                    Spacing.xs,
                  ),
                  child: Row(
                    children: [
                      if (tab.isStartPage)
                        const TintedIcon(Icons.add_rounded, size: 24)
                      else
                        SiteAvatar(host: host, size: 24),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close tab',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: onClose,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(
                      Spacing.xs + Spacing.xxs,
                      0,
                      Spacing.xs + Spacing.xxs,
                      Spacing.xs + Spacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.card - 2),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [previewTop, previewBottom],
                      ),
                    ),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(Spacing.md),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (tab.isStartPage)
                          BrandMark(size: 44, isPrivate: tab.isPrivate)
                        else
                          SiteAvatar(host: host, size: 48),
                        const SizedBox(height: Spacing.sm),
                        Text(
                          tab.isStartPage ? 'Start page' : host,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cards slide up and fade in one after another when the switcher opens.
class _StaggeredEntrance extends StatelessWidget {
  const _StaggeredEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delay = (index.clamp(0, 8)) * 30;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(
        context,
        Motion.medium + Duration(milliseconds: delay),
      ),
      curve: Interval(
        delay / (Motion.medium.inMilliseconds + delay),
        1,
        curve: Motion.emphasized,
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 20),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
