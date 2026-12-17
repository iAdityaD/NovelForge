import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/relative_time.dart';
import '../../core/library/library_status.dart';
import '../../core/library/translated_language.dart';
import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/routes.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/reading_progress_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/site_avatar.dart';
import '../../ui/components/title_cover.dart';
import '../../ui/theme/tokens.dart';
import 'state/chapter_states.dart';
import 'widgets/chapter_row.dart';
import 'widgets/library_entry_sheet.dart';

/// Which chapters the title screen lists.
enum _ChapterFilter { all, unread, read }

/// A library title's own screen (UI_UX.md, Title screen): what it is and
/// where the user is, the one main action (Continue), the title's tools
/// (folder, updates, migrate, website) and its whole chapter list.
class TitleScreen extends ConsumerStatefulWidget {
  const TitleScreen({required this.titleId, super.key});

  final int titleId;

  @override
  ConsumerState<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends ConsumerState<TitleScreen> {
  _ChapterFilter _filter = _ChapterFilter.all;
  bool _oldestFirst = false;

  /// Opens [url] in Browse; with [openReader], the reader opens as soon
  /// as the engine finds the chapter's pages.
  void _open(String url, {bool openReader = false}) {
    ref
        .read(openUrlRequestsProvider.notifier)
        .post(OpenUrlRequest(url, openReader: openReader));
    context.go(AppRoutes.browse);
  }

  Future<void> _remove(LibraryTitle title) async {
    final repository = ref.read(libraryRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final removed = await repository.remove(title.id);
    if (removed == null || !mounted) return;
    context.pop();
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        content: Text('Removed ${removed.$1.name} from the library'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(repository.restore(removed)),
        ),
      ),
    );
  }

  void _fetchAllChapters(LibraryTitle title) {
    final page = title.titleUrl;
    if (page == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          persist: false,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Open any chapter of this series once, then its series page '
            'is known.',
          ),
        ),
      );
      return;
    }
    // The browser reads every page of the series' chapter list when a
    // library title's series page opens (DECISIONS.md D26).
    _open(page);
  }

  @override
  Widget build(BuildContext context) {
    final title = ref.watch(libraryTitleProvider(widget.titleId)).value;
    if (title == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ref.watch(libraryTitleProvider(widget.titleId)).isLoading
            ? const SizedBox.shrink()
            : const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'This title is no longer in your library',
              ),
      );
    }
    final progress =
        ref.watch(hostProgressProvider(title.host)).value ??
        const <String, ReadingProgressEntry>{};
    final chapters = oneUploadPerChapter(
      ref.watch(libraryChaptersProvider(widget.titleId)).value ??
          const <LibraryChapter>[],
      progress,
    );
    final states = chapterStates(
      chapters,
      progress,
      readThroughUrl: title.readThroughUrl,
    );
    final target = continueTarget(title, chapters, states);
    final newUrls = {
      for (final update
          in ref.watch(libraryUpdatesProvider).value ?? const <LibraryUpdate>[])
        if (update.title.id == title.id && update.isUnread) update.chapter.url,
    };
    final readCount = states.values
        .where((state) => state == ChapterState.read)
        .length;
    var shown = [
      for (final chapter in chapters)
        if (switch (_filter) {
          _ChapterFilter.all => true,
          _ChapterFilter.read => states[chapter.url] == ChapterState.read,
          _ChapterFilter.unread => states[chapter.url] != ChapterState.read,
        })
          chapter,
    ];
    if (_oldestFirst) shown = shown.reversed.toList();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 840;

    final header = _Header(
      title: title,
      target: target,
      chapterCount: chapters.length,
      readCount: readCount,
      onContinue: target == null
          ? null
          : () => _open(target.url, openReader: target.url != title.titleUrl),
      onFetchAll: () => _fetchAllChapters(title),
      onMigrate: () => context.push(AppRoutes.migrate(title.id)),
      onWebsite: title.titleUrl == null ? null : () => _open(title.titleUrl!),
    );

    final chapterList = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            Spacing.lg,
            Spacing.sm,
            Spacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  chapters.isEmpty ? 'Chapters' : '${chapters.length} chapters',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: _oldestFirst ? 'Newest first' : 'Oldest first',
                onPressed: () => setState(() => _oldestFirst = !_oldestFirst),
                icon: Icon(
                  _oldestFirst
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                ),
              ),
            ],
          ),
        ),
      ),
      if (chapters.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: Wrap(
              spacing: Spacing.sm,
              children: [
                for (final filter in _ChapterFilter.values)
                  ChoiceChip(
                    label: Text(switch (filter) {
                      _ChapterFilter.all => 'All',
                      _ChapterFilter.unread =>
                        'Unread ${chapters.length - readCount}',
                      _ChapterFilter.read => 'Read $readCount',
                    }),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
              ],
            ),
          ),
        ),
      if (chapters.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: Text(
              title.titleUrl == null
                  ? 'Open the series page once to list its chapters here.'
                  : 'Tap Fetch all chapters to list every chapter from the '
                        'series page, including the ones behind its page '
                        'buttons.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        )
      else
        SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (context, index) {
            final chapter = shown[index];
            return ChapterRow(
              chapter: chapter,
              state: states[chapter.url] ?? ChapterState.unread,
              progress: progress[chapter.url],
              isNew: newUrls.contains(chapter.url),
              onTap: () => _open(chapter.url, openReader: true),
            );
          },
        ),
      const SliverToBoxAdapter(child: SizedBox(height: Spacing.xxl)),
    ];

    final appBar = SliverAppBar(
      pinned: true,
      title: Text(title.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Edit entry',
          onPressed: () =>
              unawaited(showLibraryEntrySheet(context, titleId: title.id)),
          icon: const Icon(Icons.edit_outlined),
        ),
        MenuAnchor(
          builder: (context, controller, _) => IconButton(
            tooltip: 'More',
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            icon: const Icon(Icons.more_vert_rounded),
          ),
          menuChildren: [
            MenuItemButton(
              leadingIcon: const Icon(Icons.swap_horiz_rounded),
              onPressed: () => context.push(AppRoutes.migrate(title.id)),
              child: const Text('Migrate to another site'),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => unawaited(_remove(title)),
              child: const Text('Remove from library'),
            ),
          ],
        ),
      ],
    );

    if (wide) {
      // Two panes on tablets and desktops: the title on the left, its
      // chapters on the right.
      return Scaffold(
        body: CustomScrollView(
          slivers: [
            appBar,
            SliverFillRemaining(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 380,
                    child: SingleChildScrollView(child: header),
                  ),
                  VerticalDivider(
                    width: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.6),
                  ),
                  Expanded(child: CustomScrollView(slivers: chapterList)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          appBar,
          SliverToBoxAdapter(child: header),
          ...chapterList,
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.title,
    required this.target,
    required this.chapterCount,
    required this.readCount,
    required this.onContinue,
    required this.onFetchAll,
    required this.onMigrate,
    required this.onWebsite,
  });

  final LibraryTitle title;
  final ({String url, String label})? target;
  final int chapterCount;
  final int readCount;
  final VoidCallback? onContinue;
  final VoidCallback onFetchAll;
  final VoidCallback onMigrate;
  final VoidCallback? onWebsite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = LibraryStatus.fromWire(title.status);
    final lastRead = title.lastReadAt;
    final now = DateTime.now();
    final details = [
      if (title.score case final score?) '★ $score/10',
      if (TranslatedLanguage.fromCode(title.language) case final language?)
        language.label,
      ...decodeTags(title.tags),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.xl, Spacing.sm, Spacing.xl, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 112,
                height: 160,
                child: Hero(
                  tag: 'cover-${title.id}',
                  child: TitleCover(title: title),
                ),
              ),
              const SizedBox(width: Spacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: Spacing.sm),
                    Row(
                      children: [
                        SiteAvatar(host: title.host, size: 20),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            title.host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.sm),
                    Text(
                      lastRead == null
                          ? 'Not started'
                          : '${title.lastChapterLabel.isEmpty ? 'Read' : title.lastChapterLabel}'
                                ' · ${relativeTime(lastRead, now)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (chapterCount > 0) ...[
                      const SizedBox(height: Spacing.sm),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.pill),
                        child: LinearProgressIndicator(
                          value: readCount / chapterCount,
                          minHeight: 4,
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        '$readCount of $chapterCount read',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: Spacing.md),
            Wrap(
              spacing: Spacing.xs + 2,
              runSpacing: Spacing.xs + 2,
              children: [
                for (final detail in details)
                  Chip(
                    label: Text(detail),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          const SizedBox(height: Spacing.lg),
          SizedBox(
            width: double.infinity,
            height: Sizes.minTouchTarget,
            child: FilledButton.icon(
              onPressed: onContinue,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                target?.label ?? 'Nothing to continue',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          Row(
            children: [
              Expanded(
                child: MenuAnchor(
                  builder: (context, controller, _) => _ToolButton(
                    icon: Icons.folder_outlined,
                    label: status.tabLabel,
                    onTap: () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                  ),
                  menuChildren: [
                    for (final option in LibraryStatus.values)
                      MenuItemButton(
                        leadingIcon: Icon(
                          option == status
                              ? Icons.check_rounded
                              : Icons.circle_outlined,
                          size: 18,
                        ),
                        onPressed: () => unawaited(
                          ref
                              .read(libraryRepositoryProvider)
                              .setStatus(title.id, option),
                        ),
                        child: Text(option.label),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _ToolButton(
                  icon: title.trackUpdates
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  label: title.trackUpdates ? 'Tracking' : 'Not tracked',
                  selected: title.trackUpdates,
                  onTap: () => unawaited(
                    ref
                        .read(libraryRepositoryProvider)
                        .setTrackUpdates(title.id, !title.trackUpdates),
                  ),
                ),
              ),
              Expanded(
                child: _ToolButton(
                  icon: Icons.swap_horiz_rounded,
                  label: 'Migrate',
                  onTap: onMigrate,
                ),
              ),
              Expanded(
                child: _ToolButton(
                  icon: Icons.public_rounded,
                  label: 'Website',
                  onTap: onWebsite,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.md),
          Material(
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.card),
              side: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              onTap: onFetchAll,
              leading: Icon(
                Icons.playlist_add_check_rounded,
                color: colors.primary,
              ),
              title: const Text('Fetch all chapters'),
              subtitle: Text(
                'Reads every page of the chapter list. '
                'Last looked ${relativeTime(title.updatedAt, now)}.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

/// An icon above a short label, for a title's tools.
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = onTap == null
        ? colors.onSurface.withValues(alpha: 0.38)
        : selected
        ? colors.primary
        : colors.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.card),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color),
                const SizedBox(height: Spacing.xs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
