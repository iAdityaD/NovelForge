import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/relative_time.dart';
import '../../../core/library/library_status.dart';
import '../../../core/library/translated_language.dart';
import '../../../core/navigation/library_hooks.dart';
import '../../../data/db/app_database.dart';
import '../../../data/repositories/library_repository.dart';
import '../../../data/repositories/reading_progress_repository.dart';
import '../../../ui/components/section_header.dart';
import '../../../ui/theme/tokens.dart';
import '../state/chapter_states.dart';
import 'library_entry_sheet.dart';
import 'title_cover.dart';

/// A library title: cover, site, last read, status, Continue, the series
/// page and the chapter list with read / started / next states
/// (UI_UX.md, Title sheet).
Future<void> showTitleSheet(
  BuildContext context,
  int titleId,
  OpenLibraryUrl onOpen,
) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.95,
      builder: (context, scrollController) => _TitleSheet(
        titleId: titleId,
        scrollController: scrollController,
        onOpen: (url, {openReader = false}) {
          Navigator.pop(sheetContext);
          onOpen(url, openReader: openReader);
        },
        messenger: ScaffoldMessenger.maybeOf(context),
      ),
    ),
  );
}

class _TitleSheet extends ConsumerWidget {
  const _TitleSheet({
    required this.titleId,
    required this.scrollController,
    required this.onOpen,
    required this.messenger,
  });

  final int titleId;
  final ScrollController scrollController;
  final OpenLibraryUrl onOpen;
  final ScaffoldMessengerState? messenger;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(libraryRepositoryProvider);
    final removed = await repository.remove(titleId);
    if (removed == null) return;
    if (context.mounted) Navigator.pop(context);
    messenger?.showSnackBar(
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = ref.watch(libraryTitleProvider(titleId)).value;
    if (title == null) return const SizedBox(height: 200);
    final progress =
        ref.watch(hostProgressProvider(title.host)).value ??
        const <String, ReadingProgressEntry>{};
    final chapters = oneUploadPerChapter(
      ref.watch(libraryChaptersProvider(titleId)).value ??
          const <LibraryChapter>[],
      progress,
    );
    final states = chapterStates(
      chapters,
      progress,
      readThroughUrl: title.readThroughUrl,
    );
    final target = continueTarget(title, chapters, states);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = LibraryStatus.fromWire(title.status);
    final lastRead = title.lastReadAt;
    final titleUrl = title.titleUrl;

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.only(
        bottom: Spacing.xl + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            0,
            Spacing.xl,
            Spacing.lg,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 104,
                height: 148,
                child: TitleCover(title: title, width: 104),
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
                    const SizedBox(height: Spacing.xs),
                    Text(
                      title.host,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: Spacing.sm),
                    Text(
                      lastRead == null
                          ? (title.readThroughUrl != null &&
                                    title.lastChapterLabel.isNotEmpty
                                ? 'Read up to ${title.lastChapterLabel}'
                                : 'Not started')
                          : '${title.lastChapterLabel.isEmpty ? 'Read' : title.lastChapterLabel}'
                                ' · page ${title.lastPageIndex + 1} of '
                                '${title.lastPageCount} · '
                                '${relativeTime(lastRead, DateTime.now())}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (_detailsLine(title) case final details?) ...[
                      const SizedBox(height: Spacing.xs),
                      Text(
                        details,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        MenuAnchor(
                          builder: (context, controller, _) =>
                              FilledButton.tonalIcon(
                                onPressed: () => controller.isOpen
                                    ? controller.close()
                                    : controller.open(),
                                icon: const Icon(Icons.expand_more_rounded),
                                label: Text(status.label),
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
                                      .setStatus(titleId, option),
                                ),
                                child: Text(option.label),
                              ),
                          ],
                        ),
                        IconButton(
                          tooltip: 'Edit entry',
                          onPressed: () => unawaited(
                            showLibraryEntrySheet(context, titleId: titleId),
                          ),
                          icon: const Icon(Icons.tune_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: target == null
                      ? null
                      : () => onOpen(
                          target.url,
                          openReader: target.url != titleUrl,
                        ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    target?.label ?? 'Nothing to continue',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              OutlinedButton.icon(
                onPressed: titleUrl == null ? null : () => onOpen(titleUrl),
                icon: const Icon(Icons.list_rounded),
                label: const Text('Chapters'),
              ),
            ],
          ),
        ),
        if (chapters.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.lg,
              Spacing.xl,
              0,
            ),
            child: Text(
              titleUrl == null
                  ? 'Open the series page once to see its chapters here.'
                  : 'Open Chapters once to list them here.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          SectionHeader('${chapters.length} chapters'),
          for (final chapter in chapters)
            _ChapterRow(
              chapter: chapter,
              state: states[chapter.url] ?? ChapterState.unread,
              progress: progress[chapter.url],
              onTap: () => onOpen(chapter.url, openReader: true),
            ),
        ],
        const SizedBox(height: Spacing.md),
        Center(
          child: TextButton.icon(
            onPressed: () => _remove(context, ref),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Remove from library'),
          ),
        ),
      ],
    );
  }
}

/// Score, language, start date and tags, when the user set any.
String? _detailsLine(LibraryTitle title) {
  final parts = [
    if (title.score case final score?) '★ $score/10',
    if (TranslatedLanguage.fromCode(title.language) case final language?)
      language.label,
    if (title.startedOn case final started?)
      'Started ${started.day}/${started.month}/${started.year}',
    ...decodeTags(title.tags),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.chapter,
    required this.state,
    required this.progress,
    required this.onTap,
  });

  final LibraryChapter chapter;
  final ChapterState state;
  final ReadingProgressEntry? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final progress = this.progress;
    final (Widget? trailing, Color? labelColor) = switch (state) {
      ChapterState.read => (
        Icon(Icons.check_circle_rounded, color: colors.outline, size: 20),
        colors.onSurfaceVariant,
      ),
      ChapterState.started => (
        Text(
          progress == null
              ? 'Started'
              : 'Page ${progress.pageIndex + 1}/${progress.pageCount}',
          style: theme.textTheme.labelMedium?.copyWith(color: colors.tertiary),
        ),
        null,
      ),
      ChapterState.next => (
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md,
              vertical: Spacing.xs,
            ),
            child: Text(
              'Next',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onPrimaryContainer,
              ),
            ),
          ),
        ),
        colors.primary,
      ),
      ChapterState.unread => (null, null),
    };
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      title: Text(
        chapter.label,
        style: theme.textTheme.bodyLarge?.copyWith(color: labelColor),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
