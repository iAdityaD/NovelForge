import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/tokens.dart';
import '../state/reader_chapter.dart';

/// Shown after the last page: next chapter first, then previous and back
/// to the page (UI_UX.md, Reader).
class EndOfChapter extends StatelessWidget {
  const EndOfChapter({
    required this.chapter,
    required this.onNext,
    required this.onPrevious,
    required this.onBackToPage,
    this.loadingPages = 0,
    super.key,
  });

  /// Pages the site has not loaded yet (v7). While above zero this is not
  /// the end: it says more pages are coming.
  final int loadingPages;

  final ReaderChapter chapter;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final VoidCallback onBackToPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Card(
          elevation: 0,
          color: colors.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.sheet),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.auto_stories_rounded,
                  color: colors.primary,
                  size: 36,
                ),
                const SizedBox(height: Spacing.md),
                if (loadingPages > 0) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: Spacing.md),
                  Text(
                    'Loading $loadingPages more '
                    '${loadingPages == 1 ? 'page' : 'pages'}…',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: Spacing.md),
                ],
                Text(
                  chapter.chapterLabel.isEmpty
                      ? 'End of chapter'
                      : 'End of ${chapter.chapterLabel}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                if (chapter.titleName.isNotEmpty) ...[
                  const SizedBox(height: Spacing.xs),
                  Text(
                    chapter.titleName,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: Spacing.xl),
                FilledButton.icon(
                  onPressed: onNext,
                  icon: const Icon(Icons.skip_next_rounded),
                  label: Text(
                    onNext == null ? 'No next chapter found' : 'Next chapter',
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                OutlinedButton.icon(
                  onPressed: onPrevious,
                  icon: const Icon(Icons.skip_previous_rounded),
                  label: const Text('Previous chapter'),
                ),
                const SizedBox(height: Spacing.xs),
                TextButton(
                  onPressed: onBackToPage,
                  child: const Text('Back to page'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
