import 'package:material_ui/material_ui.dart';

import '../../../engine_host/bridge/engine_models.dart';
import '../../../engine_host/reader_offer.dart';
import '../../../engine_host/signal_labels.dart';
import '../../../ui/components/section_header.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/theme/tokens.dart';

/// What the engine found on the page: chapter, pages, navigation, and why
/// it believes this is a chapter. [onOpenReader] is null when the reader
/// can't show this page (text chapters for now).
Future<void> showChapterSheet(
  BuildContext context,
  ReaderOffer offer, {
  VoidCallback? onOpenReader,
  VoidCallback? onFixPage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ChapterSheet(
      offer: offer,
      onOpenReader: onOpenReader,
      onFixPage: onFixPage,
    ),
  );
}

class _ChapterSheet extends StatelessWidget {
  const _ChapterSheet({
    required this.offer,
    required this.onOpenReader,
    required this.onFixPage,
  });

  final ReaderOffer offer;
  final VoidCallback? onOpenReader;

  /// "Fix this page" when pages or buttons are wrong (UI_UX.md principle 9).
  final VoidCallback? onFixPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final extraction = offer.extraction;
    final title = extraction?.titleName;
    final percent = (offer.confidence * 100).round();
    final dropped = <DropReason, int>{};
    for (final image in extraction?.dropped ?? const <DroppedImage>[]) {
      dropped[image.reason] = (dropped[image.reason] ?? 0) + 1;
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.only(bottom: Spacing.xl),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null && title != offer.headline)
                  Text(
                    title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                Text(offer.headline, style: theme.textTheme.headlineSmall),
                const SizedBox(height: Spacing.lg),
                Row(
                  children: [
                    if (offer.kind == PageKind.chapterImages) ...[
                      _Stat(value: '${offer.pageCount}', label: 'pages'),
                      _Stat(
                        value: '${offer.uncertainCount}',
                        label: 'uncertain',
                      ),
                      _Stat(value: '${offer.pendingCount}', label: 'loading'),
                    ] else
                      _Stat(
                        value: '${offer.analysis.textParagraphs ?? 0}',
                        label: 'paragraphs',
                      ),
                  ],
                ),
                const SizedBox(height: Spacing.lg),
                Row(
                  children: [
                    Text('Confidence', style: theme.textTheme.labelLarge),
                    const Spacer(),
                    Text(
                      '$percent%',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  child: LinearProgressIndicator(
                    value: offer.confidence,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onOpenReader == null
                        ? null
                        : () {
                            Navigator.pop(context);
                            onOpenReader!();
                          },
                    icon: const Icon(Icons.auto_stories_rounded),
                    label: const Text('Open reader'),
                  ),
                ),
                if (onFixPage != null) ...[
                  const SizedBox(height: Spacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onFixPage!();
                      },
                      icon: const Icon(Icons.build_outlined),
                      label: const Text(
                        'Pages or buttons wrong? Fix this page',
                      ),
                    ),
                  ),
                ],
                if (onOpenReader == null) ...[
                  const SizedBox(height: Spacing.sm),
                  Center(
                    child: Text(
                      'The reader shows image chapters for now.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (extraction != null) ...[
            const SectionHeader('Chapter navigation'),
            _NavRow(
              icon: Icons.skip_previous_rounded,
              label: 'Previous chapter',
              link: extraction.prev,
            ),
            _NavRow(
              icon: Icons.skip_next_rounded,
              label: 'Next chapter',
              link: extraction.next,
            ),
            _NavRow(
              icon: Icons.format_list_bulleted_rounded,
              label: 'Chapter list',
              link: extraction.chapterList,
            ),
          ],
          if (dropped.isNotEmpty) ...[
            const SectionHeader('Left out'),
            for (final MapEntry(key: reason, value: count) in dropped.entries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Spacing.xl,
                ),
                leading: const TintedIcon(
                  Icons.remove_circle_outline_rounded,
                  tint: IconTint.neutral,
                ),
                title: Text(reason.label),
                trailing: Text('$count', style: theme.textTheme.labelLarge),
              ),
          ],
          if (offer.analysis.signals.isNotEmpty) ...[
            const SectionHeader('Why NovelForge thinks so'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final signal in offer.analysis.signals)
                    Chip(label: Text(describeSignal(signal))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        margin: const EdgeInsetsDirectional.only(end: Spacing.sm),
        padding: const EdgeInsets.symmetric(vertical: Spacing.md),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Column(
          children: [
            Text(value, style: theme.textTheme.titleLarge),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({required this.icon, required this.label, required this.link});

  final IconData icon;
  final String label;
  final NavLink? link;

  @override
  Widget build(BuildContext context) {
    final link = this.link;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      leading: TintedIcon(
        icon,
        tint: link == null ? IconTint.neutral : IconTint.secondary,
      ),
      title: Text(label),
      subtitle: Text(
        link == null ? 'Not found on this page' : link.url,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      enabled: link != null,
    );
  }
}
