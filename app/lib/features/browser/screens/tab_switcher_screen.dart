import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../ui/components/empty_state.dart';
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
      unawaited(registry.release(tab.tab.id));
    }
    if (closed.isEmpty) return;
    showUndoSnackBar(
      context,
      message: '${closed.length} ${_showPrivate ? 'private ' : ''}tabs closed',
      onUndo: () => _tabs.restoreAll(closed),
    );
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
    // Private section uses the dark theme so it is never mistaken for normal.
    final theme = _showPrivate ? AppTheme.dark() : Theme.of(context);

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
          icon: const Icon(Icons.add),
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
            : GridView.builder(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.md,
                  Spacing.md,
                  Spacing.md,
                  96,
                ),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: Spacing.md,
                  crossAxisSpacing: Spacing.md,
                  childAspectRatio: 0.9,
                ),
                itemCount: tabs.length,
                itemBuilder: (context, index) {
                  final tab = tabs[index];
                  return Dismissible(
                    key: ValueKey(tab.id),
                    onDismissed: (_) => _close(tab),
                    child: _TabCard(
                      tab: tab,
                      isActive: tab.id == state.activeTabId,
                      onTap: () => _select(tab),
                      onClose: () => _close(tab),
                    ),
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
    final title = tab.isStartPage
        ? 'New tab'
        : (tab.title.isEmpty ? displayHost(tab.url) : tab.title);

    return Semantics(
      selected: isActive,
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(
            color: isActive ? colors.primary : colors.outlineVariant,
            width: isActive ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: Spacing.md),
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
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: onClose,
                  ),
                ],
              ),
              Expanded(
                child: Container(
                  color: colors.surfaceContainerHighest,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(Spacing.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab.isStartPage
                            ? Icons.add_circle_outline
                            : Icons.public,
                        size: 32,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(height: Spacing.sm),
                      Text(
                        tab.isStartPage ? 'Start page' : displayHost(tab.url),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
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
    );
  }
}
