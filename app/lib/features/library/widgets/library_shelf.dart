import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/relative_time.dart';
import '../../../core/library/library_status.dart';
import '../../../core/navigation/library_hooks.dart';
import '../../../data/db/app_database.dart';
import '../../../data/repositories/library_repository.dart';
import '../../../ui/components/empty_state.dart';
import '../../../ui/components/title_cover.dart';
import '../../../ui/theme/tokens.dart';
import 'title_sheet.dart';

/// A home tab: covers of the titles with [status], the last chapter read
/// under each (UI_UX.md, Library).
class LibraryShelf extends ConsumerWidget {
  const LibraryShelf({required this.status, required this.onOpen, super.key});

  final LibraryStatus status;
  final OpenLibraryUrl onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(libraryShelfProvider(status));
    final list = titles.value;
    if (list == null) return const SizedBox.shrink();
    if (list.isEmpty) {
      return EmptyState(
        icon: switch (status) {
          LibraryStatus.reading => Icons.auto_stories_outlined,
          LibraryStatus.paused => Icons.pause_circle_outline_rounded,
          LibraryStatus.plan => Icons.bookmark_add_outlined,
          LibraryStatus.completed => Icons.task_alt_rounded,
          LibraryStatus.dropped => Icons.do_not_disturb_on_outlined,
        },
        title: switch (status) {
          LibraryStatus.reading => 'Nothing in Reading yet',
          LibraryStatus.paused => 'No paused titles',
          LibraryStatus.plan => 'Nothing planned yet',
          LibraryStatus.completed => 'No completed titles',
          LibraryStatus.dropped => 'No dropped titles',
        },
        message: status == LibraryStatus.reading
            ? 'Add a series from the reader or its series page, and it '
                  'shows up here with the chapter you are on.'
            : 'Move titles here from their sheet.',
      );
    }
    final now = DateTime.now();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 128).floor().clamp(3, 8);
        // Cover plus two title lines and one detail line at the user's text
        // size, so large text never overflows the tile.
        final tileWidth =
            (constraints.maxWidth -
                2 * Spacing.lg -
                (columns - 1) * Spacing.md) /
            columns;
        final textTheme = Theme.of(context).textTheme;
        final scaler = MediaQuery.textScalerOf(context);
        double lineHeight(TextStyle? style) {
          final size = style?.fontSize ?? 14;
          return scaler.scale(size) * (style?.height ?? 1.3);
        }

        final extent =
            tileWidth / 0.7 +
            Spacing.sm +
            2 * lineHeight(textTheme.titleSmall) +
            Spacing.xxs +
            lineHeight(textTheme.bodySmall) +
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
          itemCount: list.length,
          itemBuilder: (context, index) => _ShelfItem(
            title: list[index],
            now: now,
            onTap: () => showTitleSheet(context, list[index].id, onOpen),
          ),
        );
      },
    );
  }
}

class _ShelfItem extends StatelessWidget {
  const _ShelfItem({
    required this.title,
    required this.now,
    required this.onTap,
  });

  final LibraryTitle title;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lastRead = title.lastReadAt;
    final chapter = title.lastChapterLabel;
    final progress = title.lastPageCount <= 0
        ? null
        : (title.lastPageIndex + 1) / title.lastPageCount;
    return Semantics(
      button: true,
      label: title.name,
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
                  TitleCover(title: title),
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
            const SizedBox(height: Spacing.xxs),
            Text(
              chapter.isEmpty
                  ? title.host
                  : lastRead == null
                  ? chapter
                  : '$chapter · ${relativeTime(lastRead, now)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
