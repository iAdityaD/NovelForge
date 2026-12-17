import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/reader_request.dart';
import '../../core/url/address_input.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/reading_progress_repository.dart';
import '../../data/repositories/text_reader_prefs_repository.dart';
import '../../engine_host/bridge/engine_models.dart';
import '../../engine_host/engine_results.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/typography.dart';
import 'state/text_blocks.dart';

/// Progress in a text chapter is kept in tenths of the chapter, so the
/// library's "page N of M" works for novels too.
const int textProgressSteps = 10;

/// How long the next chapter may take to show its text.
const Duration textChapterLoadTimeout = Duration(seconds: 25);

/// Reader mode for text chapters (UI_UX.md, Reader mode; D33): the
/// chapter's words alone, in the user's font, size, spacing and colours,
/// with the previous and next chapter one tap away. It follows the tab's
/// engine results, like the image reader, and asks the browser to load
/// other chapters in that tab.
class TextReaderScreen extends ConsumerStatefulWidget {
  const TextReaderScreen({required this.request, super.key});

  final ReaderRequest request;

  @override
  ConsumerState<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends ConsumerState<TextReaderScreen> {
  final _scroll = ScrollController();
  String? _pendingUrl;
  bool _pendingFailed = false;
  Timer? _pendingTimer;
  String? _shownUrl;
  int _savedStep = -1;
  bool _barsVisible = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _pendingTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  PageAnalysis? get _analysis =>
      ref.read(engineResultsProvider)[widget.request.tabId]?.analysis;

  void _onScroll() {
    final position = _scroll.position;
    // Bars hide while reading down and come back on the way up.
    final direction = position.userScrollDirection;
    if (direction == ScrollDirection.reverse && _barsVisible) {
      setState(() => _barsVisible = false);
    } else if (direction == ScrollDirection.forward && !_barsVisible) {
      setState(() => _barsVisible = true);
    }
    _saveProgress();
  }

  double get _fraction {
    if (!_scroll.hasClients) return 0;
    final max = _scroll.position.maxScrollExtent;
    return max <= 0 ? 1 : (_scroll.offset / max).clamp(0, 1);
  }

  void _saveProgress() {
    final analysis = _analysis;
    final text = analysis?.text;
    if (analysis == null || text == null || widget.request.isPrivate) return;
    final step = (_fraction * (textProgressSteps - 1)).round();
    if (step <= _savedStep) return;
    _savedStep = step;
    final host = displayHost(analysis.url);
    unawaited(
      ref
          .read(readingProgressRepositoryProvider)
          .save(
            chapterUrl: analysis.url,
            host: host,
            pageIndex: step,
            pageCount: textProgressSteps,
            titleName: text.titleName ?? '',
            chapterLabel: text.chapterLabel ?? '',
          ),
    );
    final name = text.titleName;
    if (name == null || name.isEmpty) return;
    unawaited(
      ref.read(libraryRepositoryProvider).recordReading((
        host: host,
        titleName: name,
        chapterUrl: analysis.url,
        chapterLabel: text.chapterLabel ?? '',
        chapterNumber: text.chapterNumber,
        pageIndex: step,
        pageCount: textProgressSteps,
        nextUrl: text.next,
        titleUrl: null,
      )),
    );
  }

  void _goToChapter(String url) {
    _pendingTimer?.cancel();
    setState(() {
      _pendingUrl = url;
      _pendingFailed = false;
      _barsVisible = true;
    });
    ref
        .read(openUrlRequestsProvider.notifier)
        .post(OpenUrlRequest(url, isPrivate: widget.request.isPrivate));
    _pendingTimer = Timer(textChapterLoadTimeout, () {
      if (mounted) setState(() => _pendingFailed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final analysis = ref.watch(
      engineResultsProvider.select(
        (all) => all[widget.request.tabId]?.analysis,
      ),
    );
    final prefs =
        ref.watch(textReaderPrefsProvider).value ?? defaultTextReaderPrefs;
    final text = analysis?.kind == PageKind.chapterText ? analysis?.text : null;
    final pending = _pendingUrl;
    final waiting =
        pending != null && (analysis?.url != pending || text?.html == null);
    if (!waiting && pending != null) {
      _pendingTimer?.cancel();
      _pendingUrl = null;
    }
    // A new chapter starts at its top, with progress from zero.
    if (!waiting && analysis != null && analysis.url != _shownUrl) {
      _shownUrl = analysis.url;
      _savedStep = -1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });
    }
    final palette = _ReaderPalette.of(context, prefs.theme);
    final html = text?.html;
    final blocks = html == null ? const <TextBlock>[] : parseTextBlocks(html);

    final Widget body;
    if (waiting) {
      body = _pendingFailed
          ? EmptyState(
              icon: Icons.hourglass_disabled_rounded,
              title: 'The next chapter did not load',
              message: 'It may need a tap on the page first.',
              actionLabel: 'Back to the page',
              onAction: () => Navigator.pop(context),
            )
          : const Center(child: CircularProgressIndicator());
    } else if (text == null || html == null) {
      body = EmptyState(
        icon: Icons.notes_rounded,
        title: text?.tooLong ?? false
            ? 'This chapter is too long for reader mode'
            : 'No chapter text on this page',
        message: 'Read it on the page instead.',
        actionLabel: 'Back to the page',
        onAction: () => Navigator.pop(context),
      );
    } else {
      body = _ChapterText(
        scroll: _scroll,
        blocks: blocks,
        prefs: prefs,
        palette: palette,
        text: text,
        onPrevious: text.prev == null ? null : () => _goToChapter(text.prev!),
        onNext: text.next == null ? null : () => _goToChapter(text.next!),
      );
    }

    final minutes = (wordCount(blocks) / 230).ceil();
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: palette.background,
        colorScheme: Theme.of(context).colorScheme
            .copyWith(surface: palette.background, onSurface: palette.text),
      ),
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: AnimatedSlide(
            offset: _barsVisible ? Offset.zero : const Offset(0, -1),
            duration: Motion.of(context, Motion.medium),
            curve: Motion.standard,
            child: AppBar(
              backgroundColor: palette.background,
              foregroundColor: palette.text,
              surfaceTintColor: Colors.transparent,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text?.chapterLabel ?? 'Reader mode',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: palette.text),
                  ),
                  if (text?.titleName case final name?)
                    Text(
                      blocks.isEmpty ? name : '$name · $minutes min read',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: palette.muted),
                    ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Text and colours',
                  onPressed: () => showTextReaderSettings(context),
                  icon: const Icon(Icons.text_fields_rounded),
                ),
              ],
            ),
          ),
        ),
        body: Column(
          children: [
            Expanded(child: body),
            if (!waiting && text != null)
              _ProgressLine(scroll: _scroll, color: palette.accent),
          ],
        ),
      ),
    );
  }
}

/// The chapter's blocks in a readable column, with previous / next at the
/// end.
class _ChapterText extends StatelessWidget {
  const _ChapterText({
    required this.scroll,
    required this.blocks,
    required this.prefs,
    required this.palette,
    required this.text,
    required this.onPrevious,
    required this.onNext,
  });

  final ScrollController scroll;
  final List<TextBlock> blocks;
  final TextReaderPrefs prefs;
  final _ReaderPalette palette;
  final TextChapter text;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final base = textReaderStyle(context, prefs, palette.text);
    final children = <Widget>[
      for (final block in blocks) _block(context, block, base),
      const SizedBox(height: Spacing.xl),
      _EndOfChapter(palette: palette, onPrevious: onPrevious, onNext: onNext),
      SizedBox(height: Spacing.xxl + MediaQuery.paddingOf(context).bottom),
    ];
    return SelectionArea(
      child: ListView(
        controller: scroll,
        padding: EdgeInsets.symmetric(
          horizontal: ((MediaQuery.sizeOf(context).width - prefs.maxWidth) / 2)
              .clamp(Spacing.xl, double.infinity),
          vertical: Spacing.lg,
        ),
        children: children,
      ),
    );
  }

  Widget _block(BuildContext context, TextBlock block, TextStyle base) {
    TextSpan spans(List<TextRun> runs, TextStyle style) => TextSpan(
      style: style,
      children: [
        for (final run in runs)
          TextSpan(
            text: run.text,
            style: TextStyle(
              fontWeight: run.bold ? FontWeight.w700 : null,
              fontStyle: run.italic ? FontStyle.italic : null,
            ),
          ),
      ],
    );
    final align = prefs.justify ? TextAlign.justify : TextAlign.start;
    switch (block) {
      case HeadingBlock(:final level, :final runs):
        final size =
            (base.fontSize ?? 18) *
            switch (level) {
              1 => 1.6,
              2 => 1.4,
              3 => 1.2,
              _ => 1.1,
            };
        return Padding(
          padding: const EdgeInsets.only(top: Spacing.lg, bottom: Spacing.md),
          child: Text.rich(
            spans(
              runs,
              base.copyWith(
                fontSize: size,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      case ParagraphBlock(:final runs, :final quote):
        final paragraph = Text.rich(spans(runs, base), textAlign: align);
        return Padding(
          padding: EdgeInsets.only(bottom: (base.fontSize ?? 18) * 0.9),
          child: quote
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: palette.accent, width: 3),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(left: Spacing.lg),
                    child: paragraph,
                  ),
                )
              : paragraph,
        );
      case ImageBlock(:final url):
        // Images in novels are illustrations; the browser loads them like
        // the page did. On the web some sites refuse, so a failed one just
        // takes no space.
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.md),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Image.network(
              url,
              fit: BoxFit.fitWidth,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
          ),
        );
      case RuleBlock():
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
          child: Center(
            child: Text('⁂', style: base.copyWith(color: palette.muted)),
          ),
        );
    }
  }
}

class _EndOfChapter extends StatelessWidget {
  const _EndOfChapter({
    required this.palette,
    required this.onPrevious,
    required this.onNext,
  });

  final _ReaderPalette palette;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      runSpacing: Spacing.sm,
      spacing: Spacing.sm,
      children: [
        OutlinedButton.icon(
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left_rounded),
          label: const Text('Previous'),
        ),
        FilledButton.icon(
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right_rounded),
          iconAlignment: IconAlignment.end,
          label: Text(onNext == null ? 'No next chapter' : 'Next chapter'),
        ),
      ],
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.scroll, required this.color});

  final ScrollController scroll;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: scroll,
      builder: (context, _) {
        var value = 0.0;
        if (scroll.hasClients && scroll.position.hasContentDimensions) {
          final max = scroll.position.maxScrollExtent;
          value = max <= 0 ? 1 : (scroll.offset / max).clamp(0, 1);
        }
        return LinearProgressIndicator(
          value: value,
          minHeight: 2,
          color: color,
          backgroundColor: Colors.transparent,
        );
      },
    );
  }
}

/// The body text style for [prefs].
TextStyle textReaderStyle(
  BuildContext context,
  TextReaderPrefs prefs,
  Color color,
) {
  final base = Theme.of(context).textTheme.bodyLarge ?? const TextStyle();
  return base.copyWith(
    fontSize: 17 * prefs.fontScale,
    height: prefs.lineHeight,
    color: color,
    letterSpacing: 0.1,
    // The web build has no system serif to fall back on, so it keeps the
    // bundled sans (D33).
    fontFamily: prefs.font == TextReaderFont.serif && !kIsWeb
        ? 'serif'
        : AppTypography.body,
  );
}

/// Page colours of the text reader.
class _ReaderPalette {
  const _ReaderPalette({
    required this.background,
    required this.text,
    required this.muted,
    required this.accent,
  });

  final Color background;
  final Color text;
  final Color muted;
  final Color accent;

  static _ReaderPalette of(BuildContext context, TextReaderTheme theme) {
    final colors = Theme.of(context).colorScheme;
    return switch (theme) {
      TextReaderTheme.app => _ReaderPalette(
        background: colors.surface,
        text: colors.onSurface,
        muted: colors.onSurfaceVariant,
        accent: colors.primary,
      ),
      TextReaderTheme.paper => const _ReaderPalette(
        background: Color(0xFFFBFAF7),
        text: Color(0xFF22201E),
        muted: Color(0xFF6B655F),
        accent: Color(0xFFC9381A),
      ),
      TextReaderTheme.sepia => const _ReaderPalette(
        background: Color(0xFFF4ECD8),
        text: Color(0xFF3B2F22),
        muted: Color(0xFF7A6A55),
        accent: Color(0xFFA4521F),
      ),
      TextReaderTheme.night => const _ReaderPalette(
        background: Color(0xFF1B1D22),
        text: Color(0xFFD9D6D0),
        muted: Color(0xFF9A968F),
        accent: Color(0xFFFF8A65),
      ),
      TextReaderTheme.black => const _ReaderPalette(
        background: Color(0xFF000000),
        text: Color(0xFFC8C4BE),
        muted: Color(0xFF8A867F),
        accent: Color(0xFFFF8A65),
      ),
    };
  }
}

/// Font, size, spacing, width and colours, applied as the user moves them.
Future<void> showTextReaderSettings(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const _TextReaderSettingsSheet(),
    );

class _TextReaderSettingsSheet extends ConsumerWidget {
  const _TextReaderSettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs =
        ref.watch(textReaderPrefsProvider).value ?? defaultTextReaderPrefs;
    final store = ref.read(textReaderPrefsRepositoryProvider);
    final theme = Theme.of(context);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.lg,
        Spacing.xl,
        Spacing.xs,
      ),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Text(
                'Text and colours',
                style: theme.textTheme.titleLarge,
              ),
            ),
            label('Colours'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final option in TextReaderTheme.values)
                    _ThemeSwatch(
                      theme: option,
                      selected: prefs.theme == option,
                      onTap: () => unawaited(store.setTheme(option)),
                    ),
                ],
              ),
            ),
            if (!kIsWeb) ...[
              label('Font'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                child: SegmentedButton<TextReaderFont>(
                  segments: [
                    for (final font in TextReaderFont.values)
                      ButtonSegment(value: font, label: Text(font.label)),
                  ],
                  selected: {prefs.font},
                  onSelectionChanged: (selected) =>
                      unawaited(store.setFont(selected.first)),
                ),
              ),
            ],
            label('Size ${(prefs.fontScale * 100).round()}%'),
            Slider(
              value: prefs.fontScale,
              min: 0.8,
              max: 2,
              divisions: 12,
              label: '${(prefs.fontScale * 100).round()}%',
              onChanged: (value) => unawaited(store.setFontScale(value)),
            ),
            label('Line spacing ${prefs.lineHeight.toStringAsFixed(1)}'),
            Slider(
              value: prefs.lineHeight,
              min: 1.3,
              max: 2.2,
              divisions: 9,
              label: prefs.lineHeight.toStringAsFixed(1),
              onChanged: (value) => unawaited(store.setLineHeight(value)),
            ),
            label('Column width'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: SegmentedButton<double>(
                segments: const [
                  ButtonSegment(value: 560, label: Text('Narrow')),
                  ButtonSegment(value: 680, label: Text('Medium')),
                  ButtonSegment(value: 880, label: Text('Wide')),
                ],
                selected: {
                  prefs.maxWidth <= 600
                      ? 560
                      : prefs.maxWidth <= 760
                      ? 680
                      : 880,
                },
                onSelectionChanged: (selected) =>
                    unawaited(store.setMaxWidth(selected.first)),
              ),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Spacing.xl,
              ),
              title: const Text('Justify text'),
              subtitle: const Text('Straight edges on both sides'),
              value: prefs.justify,
              onChanged: (value) => unawaited(store.setJustify(enabled: value)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final TextReaderTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _ReaderPalette.of(context, theme);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: theme.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.card),
        child: Container(
          width: 72,
          height: 56,
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            theme == TextReaderTheme.app ? 'App' : 'Aa',
            style: TextStyle(color: palette.text, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
