import 'package:material_ui/material_ui.dart';

import '../../../engine_host/bridge/engine_models.dart';
import '../../../engine_host/reader_offer.dart';
import '../../../ui/theme/palette.dart';
import '../../../ui/theme/tokens.dart';

/// Floating "Reader ready" chip shown over the page when the engine found
/// a chapter (UI_UX.md, Browser). Shows the page count and confidence.
class ReaderChip extends StatelessWidget {
  const ReaderChip({required this.offer, required this.onTap, super.key});

  final ReaderOffer offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (offer.confidence * 100).round();
    final isText = offer.kind == PageKind.chapterText;
    final pages = isText
        ? 'Text'
        : offer.pendingCount > 0
        ? '${offer.pageCount} pages · ${offer.pendingCount} loading'
        : '${offer.pageCount} pages';
    final chapter = offer.shortChapter;
    final count = chapter == null ? pages : '$chapter · $pages';
    final title = offer.isConfident ? 'Reader ready' : 'Open in reader?';

    return Semantics(
      button: true,
      label: '$title, $count, $percent percent confidence',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: Palette.emberGlow,
          borderRadius: BorderRadius.circular(Radii.pill),
          boxShadow: [
            BoxShadow(
              color: Palette.ember600.withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.sm + Spacing.xxs,
                Spacing.sm,
                Spacing.sm + Spacing.xxs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.auto_stories_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Flexible(
                    flex: 2,
                    child: Text(
                      count,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.sm,
                      vertical: Spacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Text(
                      '$percent%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animates the chip in and out as offers come and go. Swiping the chip
/// sideways hides it for the current page.
class ReaderChipSlot extends StatelessWidget {
  const ReaderChipSlot({
    required this.offer,
    required this.onTap,
    required this.onDismissed,
    super.key,
  });

  final ReaderOffer? offer;
  final ValueChanged<ReaderOffer> onTap;
  final ValueChanged<ReaderOffer> onDismissed;

  @override
  Widget build(BuildContext context) {
    final offer = this.offer;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium),
      switchInCurve: Motion.emphasized,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.4),
            end: Offset.zero,
          ).animate(animation),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
            child: child,
          ),
        ),
      ),
      child: offer == null
          ? const SizedBox.shrink(key: ValueKey('no-offer'))
          : Dismissible(
              key: ValueKey('offer-${offer.analysis.url}'),
              onDismissed: (_) => onDismissed(offer),
              child: ReaderChip(offer: offer, onTap: () => onTap(offer)),
            ),
    );
  }
}
