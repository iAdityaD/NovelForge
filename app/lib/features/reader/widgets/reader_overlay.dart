import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/tokens.dart';
import '../state/reader_chapter.dart';

/// The reader's controls over the page (UI_UX.md, Reader): back, the
/// chapter and previous / next at the top; the page counter and round
/// buttons for the library, settings and auto-scroll at the bottom.
class ReaderOverlay extends StatelessWidget {
  const ReaderOverlay({
    required this.visible,
    required this.chapter,
    required this.page,
    required this.pageCount,
    required this.playing,
    required this.inLibrary,
    required this.onClose,
    required this.onChapterTap,
    required this.onPageTap,
    required this.onAddToLibrary,
    required this.onSettings,
    required this.onPlay,
    required this.onNext,
    required this.onPrevious,
    super.key,
  });

  final bool visible;
  final ReaderChapter chapter;
  final int page;
  final int pageCount;
  final bool playing;

  /// Null when the title is unknown (or in private tabs).
  final bool? inLibrary;
  final VoidCallback onClose;
  final VoidCallback onChapterTap;
  final VoidCallback onPageTap;
  final VoidCallback onAddToLibrary;
  final VoidCallback onSettings;
  final VoidCallback onPlay;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.medium);
    final chapterLabel = chapter.chapterLabel.isNotEmpty
        ? chapter.chapterLabel
        : chapter.heading;
    final inLibrary = this.inLibrary;

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: duration,
              curve: Motion.standard,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xB3000000), Color(0x00000000)],
                  ),
                ),
                child: SizedBox(height: 120, width: double.infinity),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, -1.5),
              duration: duration,
              curve: Motion.standard,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.sm),
                  child: Row(
                    children: [
                      _RoundButton(
                        tooltip: 'Close reader',
                        icon: Icons.arrow_back_rounded,
                        onPressed: onClose,
                      ),
                      const SizedBox(width: Spacing.sm),
                      Flexible(
                        flex: 6,
                        child: _Pill(
                          tooltip: 'Chapters',
                          onPressed: onChapterTap,
                          child: Text(
                            chapterLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const Spacer(),
                      _RoundButton(
                        tooltip: 'Previous chapter',
                        icon: Icons.chevron_left_rounded,
                        onPressed: onPrevious,
                      ),
                      const SizedBox(width: Spacing.sm),
                      _RoundButton(
                        tooltip: 'Next chapter',
                        icon: Icons.chevron_right_rounded,
                        onPressed: onNext,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, 1.5),
              duration: duration,
              curve: Motion.standard,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    0,
                    Spacing.md,
                    Spacing.lg,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _Pill(
                        tooltip: 'Go to page',
                        onPressed: pageCount < 2 ? null : onPageTap,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${page + 1} / $pageCount'),
                            const Icon(Icons.arrow_drop_down_rounded),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (inLibrary != null) ...[
                            _RoundButton(
                              tooltip: inLibrary
                                  ? 'In your library'
                                  : 'Add to library',
                              icon: inLibrary
                                  ? Icons.bookmark_added_rounded
                                  : Icons.bookmark_add_outlined,
                              selected: inLibrary,
                              onPressed: inLibrary ? null : onAddToLibrary,
                            ),
                            const SizedBox(height: Spacing.sm),
                          ],
                          _RoundButton(
                            tooltip: 'Reader settings',
                            icon: Icons.settings_rounded,
                            onPressed: onSettings,
                          ),
                          const SizedBox(height: Spacing.sm),
                          _RoundButton(
                            tooltip: playing ? 'Pause' : 'Auto-scroll',
                            icon: playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            selected: playing,
                            onPressed: onPlay,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: selected
            ? colors.primaryContainer
            : colors.surfaceContainerHigh.withValues(alpha: 0.86),
        foregroundColor: selected
            ? colors.onPrimaryContainer
            : colors.onSurface,
        disabledBackgroundColor: colors.surfaceContainerHigh.withValues(
          alpha: 0.6,
        ),
        fixedSize: const Size.square(Sizes.minTouchTarget),
      ),
      icon: Icon(icon),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surfaceContainerHigh.withValues(alpha: 0.86),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.minTouchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: Center(
                widthFactor: 1,
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.labelLarge,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// At the end of a chapter with "Next chapter automatically" on: a
/// countdown to the next chapter, which the user can start now or hide.
class AutoNextPrompt extends StatelessWidget {
  const AutoNextPrompt({
    required this.secondsLeft,
    required this.onNow,
    required this.onHide,
    super.key,
  });

  final int secondsLeft;
  final VoidCallback onNow;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton.tonalIcon(
            onPressed: onNow,
            icon: const Icon(Icons.skip_next_rounded),
            label: Text('Next in $secondsLeft'),
          ),
          const SizedBox(width: Spacing.md),
          OutlinedButton(onPressed: onHide, child: const Text('Hide')),
        ],
      ),
    );
  }
}

/// A thin line along the bottom that fills as the chapter is read.
class ReadingProgressLine extends StatelessWidget {
  const ReadingProgressLine({
    required this.fraction,
    required this.height,
    required this.rtl,
    super.key,
  });

  final double fraction;
  final double height;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: SizedBox(
        height: height,
        child: ColoredBox(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
          child: FractionallySizedBox(
            alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
            widthFactor: fraction.clamp(0.0, 1.0),
            child: ColoredBox(color: colors.primary),
          ),
        ),
      ),
    );
  }
}
