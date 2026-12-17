import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/relative_time.dart';
import '../../core/library/library_status.dart';
import '../../core/navigation/routes.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/library_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/title_cover.dart';
import '../../ui/theme/tokens.dart';
import 'state/library_view.dart';

/// Library: the series the user saved, one tab per folder, in the order
/// and layout picked in the view sheet (UI_UX.md, Library). Tapping a
/// title opens its own screen.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _stopSearching() {
    _search.clear();
    setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(libraryAllProvider).value;
    final updates =
        ref.watch(libraryUpdatesProvider).value ?? const <LibraryUpdate>[];
    final unread = <int, int>{};
    for (final update in updates) {
      if (update.isUnread) {
        unread.update(update.title.id, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final view = ref.watch(libraryViewProvider);
    final tabs = <(String, LibraryStatus?)>[
      ('All', null),
      for (final status in LibraryStatus.values) (status.tabLabel, status),
    ];

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: _searching ? 0 : null,
          leading: _searching
              ? IconButton(
                  tooltip: 'Close search',
                  onPressed: _stopSearching,
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          title: _searching
              ? TextField(
                  controller: _search,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Search your library',
                    border: InputBorder.none,
                    filled: false,
                  ),
                  onChanged: (_) => setState(() {}),
                )
              : const Text('Library'),
          actions: [
            if (!_searching)
              IconButton(
                tooltip: 'Search your library',
                onPressed: () => setState(() => _searching = true),
                icon: const Icon(Icons.search_rounded),
              )
            else if (_search.text.isNotEmpty)
              IconButton(
                tooltip: 'Clear',
                onPressed: () => setState(_search.clear),
                icon: const Icon(Icons.close_rounded),
              ),
            IconButton(
              tooltip: 'Sort, filter and layout',
              onPressed: () => showLibraryViewSheet(context),
              icon: Badge(
                isLabelVisible:
                    view.onlyWithNewChapters ||
                    view.sort != LibrarySort.lastRead,
                smallSize: 8,
                child: const Icon(Icons.tune_rounded),
              ),
            ),
          ],
          bottom: all == null || all.isEmpty
              ? null
              : TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerHeight: 0,
                  tabs: [
                    for (final (label, status) in tabs)
                      Tab(
                        child: _TabLabel(
                          label: label,
                          count: all
                              .where(
                                (title) =>
                                    status == null ||
                                    title.status == status.wireName,
                              )
                              .length,
                        ),
                      ),
                  ],
                ),
        ),
        body: all == null
            ? const SizedBox.shrink()
            : all.isEmpty
            ? EmptyState(
                icon: Icons.collections_bookmark_outlined,
                title: 'Your library is empty',
                message:
                    'Open a series on any site in Browse and tap Add to '
                    'library. Its chapters, progress and new chapters show '
                    'up here.',
                actionLabel: 'Browse sites',
                onAction: () => context.go(AppRoutes.browse),
              )
            : TabBarView(
                children: [
                  for (final (_, status) in tabs)
                    _Shelf(
                      titles: arrangeTitles(
                        [
                          for (final title in all)
                            if (status == null ||
                                title.status == status.wireName)
                              title,
                        ],
                        view: view,
                        unread: unread,
                        query: _search.text,
                      ),
                      unread: unread,
                      view: view,
                      status: status,
                      filtered:
                          _search.text.trim().isNotEmpty ||
                          view.onlyWithNewChapters,
                    ),
                ],
              ),
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        const SizedBox(width: Spacing.xs + 2),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm - 2,
              vertical: 1,
            ),
            child: Text(
              '$count',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.titles,
    required this.unread,
    required this.view,
    required this.status,
    required this.filtered,
  });

  final List<LibraryTitle> titles;
  final Map<int, int> unread;
  final LibraryView view;
  final LibraryStatus? status;
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    if (titles.isEmpty) {
      return EmptyState(
        icon: filtered ? Icons.search_off_rounded : Icons.folder_open_outlined,
        title: filtered
            ? 'No titles match'
            : 'Nothing in ${status?.label ?? 'your library'} yet',
        message: filtered
            ? 'Try another search, or turn off "Only with new chapters".'
            : 'Move a title here from its screen: tap its folder under '
                  'the title.',
      );
    }
    void open(LibraryTitle title) => context.push(AppRoutes.title(title.id));
    final now = DateTime.now();

    if (view.layout == LibraryLayout.list) {
      return ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        itemCount: titles.length,
        itemBuilder: (context, index) {
          final title = titles[index];
          return _ListItem(
            title: title,
            unread: unread[title.id] ?? 0,
            showSite: view.showSiteNames,
            now: now,
            onTap: () => open(title),
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final minTile = view.layout == LibraryLayout.compact ? 96.0 : 128.0;
        final columns = (constraints.maxWidth / minTile).floor().clamp(
          view.layout == LibraryLayout.compact ? 4 : 3,
          10,
        );
        final tileWidth =
            (constraints.maxWidth -
                2 * Spacing.lg -
                (columns - 1) * Spacing.md) /
            columns;
        final textTheme = Theme.of(context).textTheme;
        final scaler = MediaQuery.textScalerOf(context);
        double lineHeight(TextStyle? style) =>
            scaler.scale(style?.fontSize ?? 14) * (style?.height ?? 1.3);
        // Cover plus two title lines and one detail line at the user's
        // text size, so large text never overflows a tile.
        final extent =
            tileWidth / 0.7 +
            Spacing.sm +
            2 * lineHeight(textTheme.titleSmall) +
            Spacing.xxs +
            (view.showSiteNames ? lineHeight(textTheme.bodySmall) : 0) +
            Spacing.xs;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.lg,
            Spacing.lg,
            Spacing.xxl,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: Spacing.lg,
            crossAxisSpacing: Spacing.md,
            mainAxisExtent: extent,
          ),
          itemCount: titles.length,
          itemBuilder: (context, index) {
            final title = titles[index];
            return _GridItem(
              title: title,
              unread: unread[title.id] ?? 0,
              showDetail: view.showSiteNames,
              now: now,
              onTap: () => open(title),
            );
          },
        );
      },
    );
  }
}

String _detail(LibraryTitle title, DateTime now) {
  final chapter = title.lastChapterLabel;
  final lastRead = title.lastReadAt;
  if (chapter.isEmpty) return title.host;
  if (lastRead == null) return chapter;
  return '$chapter · ${relativeTime(lastRead, now)}';
}

double? _progress(LibraryTitle title) => title.lastPageCount <= 0
    ? null
    : (title.lastPageIndex + 1) / title.lastPageCount;

/// Count of new chapters on a cover's corner.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: '$count new chapters',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.sm,
            vertical: Spacing.xxs,
          ),
          child: Text(
            '$count new',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _GridItem extends StatelessWidget {
  const _GridItem({
    required this.title,
    required this.unread,
    required this.showDetail,
    required this.now,
    required this.onTap,
  });

  final LibraryTitle title;
  final int unread;
  final bool showDetail;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _progress(title);
    return Semantics(
      button: true,
      label: unread > 0 ? '${title.name}, $unread new chapters' : title.name,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 0.7,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'cover-${title.id}',
                    child: TitleCover(title: title),
                  ),
                  if (unread > 0)
                    Positioned(
                      top: Spacing.sm,
                      left: Spacing.sm,
                      child: _UnreadBadge(unread),
                    ),
                  if (progress != null)
                    Positioned(
                      left: Spacing.sm,
                      right: Spacing.sm,
                      bottom: Spacing.sm,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.pill),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          backgroundColor: Colors.black.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              title.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            if (showDetail) ...[
              const SizedBox(height: Spacing.xxs),
              Text(
                _detail(title, now),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ListItem extends StatelessWidget {
  const _ListItem({
    required this.title,
    required this.unread,
    required this.showSite,
    required this.now,
    required this.onTap,
  });

  final LibraryTitle title;
  final int unread;
  final bool showSite;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _progress(title);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.xs,
      ),
      leading: SizedBox(
        width: 44,
        height: 62,
        child: Hero(
          tag: 'cover-${title.id}',
          child: TitleCover(title: title, width: 44),
        ),
      ),
      title: Text(title.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            showSite && title.lastChapterLabel.isNotEmpty
                ? '${_detail(title, now)} · ${title.host}'
                : _detail(title, now),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (progress != null) ...[
            const SizedBox(height: Spacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.pill),
              child: LinearProgressIndicator(value: progress, minHeight: 3),
            ),
          ],
        ],
      ),
      trailing: unread > 0
          ? _UnreadBadge(unread)
          : Icon(Icons.chevron_right_rounded, color: theme.colorScheme.outline),
    );
  }
}

/// Sort, filter and layout for Library, applied as the user taps.
Future<void> showLibraryViewSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const _LibraryViewSheet(),
    );

class _LibraryViewSheet extends ConsumerWidget {
  const _LibraryViewSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(libraryViewProvider);
    final notifier = ref.read(libraryViewProvider.notifier);
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Text('View', style: theme.textTheme.titleLarge),
            ),
            const SectionHeader('Sort by'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final sort in LibrarySort.values)
                    ChoiceChip(
                      label: Text(sort.label),
                      selected: view.sort == sort,
                      onSelected: (_) =>
                          notifier.update(view.copyWith(sort: sort)),
                    ),
                ],
              ),
            ),
            const SectionHeader('Layout'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: SegmentedButton<LibraryLayout>(
                segments: [
                  for (final layout in LibraryLayout.values)
                    ButtonSegment(
                      value: layout,
                      label: Text(layout.label),
                      icon: Icon(switch (layout) {
                        LibraryLayout.comfortable => Icons.grid_view_rounded,
                        LibraryLayout.compact => Icons.apps_rounded,
                        LibraryLayout.list => Icons.view_list_rounded,
                      }),
                    ),
                ],
                selected: {view.layout},
                onSelectionChanged: (selected) =>
                    notifier.update(view.copyWith(layout: selected.first)),
              ),
            ),
            const SectionHeader('Show'),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Spacing.xl,
              ),
              title: const Text('Only with new chapters'),
              subtitle: const Text('Hide titles you are caught up on'),
              value: view.onlyWithNewChapters,
              onChanged: (value) =>
                  notifier.update(view.copyWith(onlyWithNewChapters: value)),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Spacing.xl,
              ),
              title: const Text('Last chapter under each title'),
              subtitle: const Text('Or just the covers and names'),
              value: view.showSiteNames,
              onChanged: (value) =>
                  notifier.update(view.copyWith(showSiteNames: value)),
            ),
          ],
        ),
      ),
    );
  }
}
