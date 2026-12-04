import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/db/app_database.dart';
import '../../../data/repositories/shortcut_repository.dart';
import '../../../data/repositories/site_icon_repository.dart';
import '../../../ui/components/section_header.dart';
import '../../../ui/components/shortcut_tile.dart';
import '../../../ui/theme/tokens.dart';
import '../state/home_tools.dart';
import '../state/visited_sites.dart';
import 'shortcut_icon.dart';

/// Full-height sheet to add, remove and reorder home shortcuts. Sites come
/// from the user's own history or from what they type; the app suggests no
/// sites of its own.
Future<void> showShortcutsEditor(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => const _ShortcutsEditor(),
  );
}

class _ShortcutsEditor extends ConsumerStatefulWidget {
  const _ShortcutsEditor();

  @override
  ConsumerState<_ShortcutsEditor> createState() => _ShortcutsEditorState();
}

class _ShortcutsEditorState extends ConsumerState<_ShortcutsEditor> {
  final _search = TextEditingController();
  String _query = '';

  /// Order while dragging, before it is saved.
  List<int>? _pendingOrder;
  int? _dropTargetId;

  ShortcutRepository get _repository => ref.read(shortcutRepositoryProvider);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _add(String url, String title) =>
      unawaited(_repository.add(url: url, title: title));

  void _remove(Shortcut shortcut) => unawaited(_repository.remove(shortcut.id));

  void _move(List<Shortcut> shortcuts, int draggedId, int targetId) {
    final ids = _pendingOrder ?? [for (final s in shortcuts) s.id];
    final from = ids.indexOf(draggedId);
    final to = ids.indexOf(targetId);
    if (from < 0 || to < 0 || from == to) return;
    final reordered = [...ids]
      ..removeAt(from)
      ..insert(to, draggedId);
    setState(() {
      _pendingOrder = reordered;
      _dropTargetId = null;
    });
    unawaited(_repository.reorder(reordered));
  }

  /// A typed domain or URL that can be added directly, or null.
  String? get _typedUrl {
    final text = _query.trim();
    if (text.isEmpty || text.contains(' ') || !text.contains('.')) return null;
    final resolved = resolveAddressInput(text);
    final uri = Uri.tryParse(resolved);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) return null;
    return '${uri.scheme}://${uri.host}/';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shortcuts = ref.watch(shortcutsProvider).value ?? const <Shortcut>[];
    final icons = ref.watch(siteIconsProvider).value ?? const {};
    final visited =
        ref.watch(visitedSitesProvider).value ?? const <VisitedSite>[];

    final order = _pendingOrder;
    final ordered = order == null
        ? shortcuts
        : ([...shortcuts]..sort((a, b) {
            final ia = order.indexOf(a.id);
            final ib = order.indexOf(b.id);
            return (ia < 0 ? 1 << 20 : ia).compareTo(ib < 0 ? 1 << 20 : ib);
          }));
    final addedUrls = {for (final s in shortcuts) s.url};
    final addedHosts = {for (final s in shortcuts) displayHost(s.url)};
    final query = _query.trim().toLowerCase();
    final tools = [
      for (final tool in HomeTool.values)
        if (!addedUrls.contains(tool.url) &&
            (query.isEmpty || tool.label.toLowerCase().contains(query)))
          tool,
    ];
    final sites = [
      for (final site in visited)
        if (!addedHosts.contains(site.host) &&
            (query.isEmpty ||
                site.host.contains(query) ||
                siteNameFromHost(site.host).toLowerCase().contains(query)))
          site,
    ].take(24).toList();
    final typed = _typedUrl;
    final typedHost = typed == null ? null : displayHost(typed);
    final showTyped =
        typedHost != null &&
        !addedHosts.contains(typedHost) &&
        !sites.any((site) => site.host == typedHost);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xs,
              Spacing.sm,
              Spacing.xs,
              0,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    'Shortcuts',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const SizedBox(width: Sizes.minTouchTarget),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: Spacing.lg),
              children: [
                SectionHeader(
                  'On your home',
                  trailing: shortcuts.length > 1
                      ? Text(
                          'Hold and drag to reorder',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
                if (ordered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.xl,
                      vertical: Spacing.sm,
                    ),
                    child: Text(
                      'Nothing yet. Add sites you read below.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  _TileGrid(
                    children: [
                      for (final shortcut in ordered)
                        _DraggableShortcut(
                          shortcut: shortcut,
                          highlighted: _dropTargetId == shortcut.id,
                          onHover: (hovering) => setState(
                            () => _dropTargetId = hovering ? shortcut.id : null,
                          ),
                          onDrop: (draggedId) =>
                              _move(ordered, draggedId, shortcut.id),
                          child: ShortcutTile(
                            icon: ShortcutIcon(url: shortcut.url, icons: icons),
                            label: shortcut.title,
                            badge: ShortcutBadge.remove,
                            onTap: () => _remove(shortcut),
                          ),
                        ),
                    ],
                  ),
                if (tools.isNotEmpty) ...[
                  const SectionHeader('Tools'),
                  _TileGrid(
                    children: [
                      for (final tool in tools)
                        ShortcutTile(
                          icon: ShortcutIcon(url: tool.url, icons: icons),
                          label: tool.label,
                          badge: ShortcutBadge.add,
                          onTap: () => _add(tool.url, tool.label),
                        ),
                    ],
                  ),
                ],
                const SectionHeader('Sites you visit'),
                if (sites.isEmpty && !showTyped)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.xl,
                      vertical: Spacing.sm,
                    ),
                    child: Text(
                      query.isEmpty && visited.isNotEmpty
                          ? 'Every site you have visited is already on your '
                                'home. Type an address below to add another.'
                          : query.isEmpty
                          ? 'Sites you open will show up here. You can also '
                                'type a site address below.'
                          : 'No visited site matches. Type a full address '
                                'like example.com to add it.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  _TileGrid(
                    children: [
                      if (showTyped)
                        ShortcutTile(
                          icon: ShortcutIcon(url: typed!, icons: icons),
                          label: siteNameFromHost(typedHost),
                          badge: ShortcutBadge.add,
                          onTap: () {
                            _add(typed, siteNameFromHost(typedHost));
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                      for (final site in sites)
                        ShortcutTile(
                          icon: ShortcutIcon(url: site.url, icons: icons),
                          label: siteNameFromHost(site.host),
                          badge: ShortcutBadge.add,
                          onTap: () =>
                              _add(site.url, siteNameFromHost(site.host)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Spacing.lg),
              child: SearchBar(
                controller: _search,
                hintText: 'Search by site name or address',
                leading: const Icon(Icons.search_rounded),
                keyboardType: TextInputType.url,
                onChanged: (value) => setState(() => _query = value),
                trailing: [
                  if (_query.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Four-across grid of shortcut tiles that keeps tile widths fixed.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / ShortcutTile.width)
              .floor()
              .clamp(4, 8);
          final spacing =
              (constraints.maxWidth - columns * ShortcutTile.width) /
              (columns - 1);
          return Wrap(
            spacing: spacing.clamp(0, 48),
            runSpacing: Spacing.md,
            children: children,
          );
        },
      ),
    );
  }
}

class _DraggableShortcut extends StatelessWidget {
  const _DraggableShortcut({
    required this.shortcut,
    required this.highlighted,
    required this.onHover,
    required this.onDrop,
    required this.child,
  });

  final Shortcut shortcut;
  final bool highlighted;
  final ValueChanged<bool> onHover;
  final ValueChanged<int> onDrop;
  final ShortcutTile child;

  @override
  Widget build(BuildContext context) {
    final tile = ShortcutTile(
      icon: child.icon,
      label: child.label,
      badge: child.badge,
      onTap: child.onTap,
      highlighted: highlighted,
    );
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) {
        final accept = details.data != shortcut.id;
        if (accept) onHover(true);
        return accept;
      },
      onLeave: (_) => onHover(false),
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidates, rejected) => LongPressDraggable<int>(
        data: shortcut.id,
        feedback: Material(
          type: MaterialType.transparency,
          child: Transform.scale(scale: 1.08, child: tile),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: tile),
        child: tile,
      ),
    );
  }
}
