import 'package:material_ui/material_ui.dart';

import '../../../data/db/app_database.dart';
import '../../../ui/theme/tokens.dart';
import '../state/chapter_states.dart';

/// One chapter in a title's list: its label, and read / started (with
/// the page) / next badges.
class ChapterRow extends StatelessWidget {
  const ChapterRow({
    required this.chapter,
    required this.state,
    required this.progress,
    required this.onTap,
    this.isNew = false,
    this.indent = Spacing.xl,
    super.key,
  });

  final LibraryChapter chapter;
  final ChapterState state;
  final ReadingProgressEntry? progress;
  final VoidCallback onTap;

  /// Found by the last look at the series page and not read yet.
  final bool isNew;
  final double indent;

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
      contentPadding: EdgeInsets.symmetric(horizontal: indent),
      title: Row(
        children: [
          if (isNew) ...[
            Semantics(
              label: 'New',
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: Spacing.sm),
          ],
          Expanded(
            child: Text(
              chapter.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: labelColor,
                fontWeight: isNew ? FontWeight.w700 : null,
              ),
            ),
          ),
        ],
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
