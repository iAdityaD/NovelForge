import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/images/chapter_page_image.dart';
import '../../core/images/page_image_fetcher.dart';
import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/reader_request.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/reading_progress_repository.dart';
import '../../engine_host/bridge/engine_models.dart';
import '../../engine_host/bridge/protocol.dart';
import '../../engine_host/engine_results.dart';
import '../../engine_host/page_analyzer.dart';
import '../../engine_host/tab_engines.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import 'state/chapter_neighbours.dart';
import 'state/chapter_parts.dart';
import 'state/reader_chapter.dart';
import 'state/reading_mode.dart';
import 'state/vertical_layout.dart';
import 'widgets/end_of_chapter.dart';
import 'widgets/reader_page.dart';
import 'widgets/reader_settings_sheet.dart';

/// How long the reader waits for the next chapter's pages.
const Duration chapterLoadTimeout = Duration(seconds: 25);

/// Pending marker when the reader pressed the page's own next / previous
/// button: any other chapter that shows up in the tab is the one.
const String _pressedButton = 'button:';

/// Full-screen reader for the chapter in a tab (UI_UX.md, Reader). Pages
/// come from the engine's analysis of the tab, so lazy pages that appear
/// later join the chapter, and next/previous load in the tab itself.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({required this.request, super.key});

  final ReaderRequest request;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  ReaderChapter? _chapter;
  VerticalLayout _layout = VerticalLayout(const []);
  ReadingMode _mode = ReadingMode.vertical;
  int _page = 0;
  bool _controls = false;

  /// Chapter the user asked for, until its pages arrive.
  String? _pendingUrl;
  bool _pendingFailed = false;
  Timer? _pendingTimer;
  Timer? _saveTimer;

  /// Pages of a chapter split over several page URLs, while they load.
  ChapterPartPages? _parts;
  int _partsGeneration = 0;

  /// Saved page to return to once enough of a split chapter has loaded.
  int? _resumeIndex;

  /// Next / previous from the library's chapter list, for pages without
  /// links or buttons.
  ({String? next, String? prev}) _listed = (next: null, prev: null);

  final ScrollController _scroll = ScrollController();
  PageController _pager = PageController();
  final TransformationController _zoom = TransformationController();
  bool _zoomed = false;
  double _width = 0;
  double _height = 0;

  String get _tabId => widget.request.tabId;

  // Kept from initState: dispose saves progress and can't use ref.
  late final ReadingProgressRepository _progress;
  late final LibraryRepository _library;

  @override
  void initState() {
    super.initState();
    _progress = ref.read(readingProgressRepositoryProvider);
    _library = ref.read(libraryRepositoryProvider);
    _scroll.addListener(_onVerticalScroll);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    final analysis = ref.read(engineResultsProvider)[_tabId]?.analysis;
    final chapter = ReaderChapter.fromAnalysis(analysis);
    if (chapter != null) _showChapter(chapter, initial: true);
  }

  @override
  void dispose() {
    _saveNow();
    _pendingTimer?.cancel();
    _saveTimer?.cancel();
    _scroll.dispose();
    _pager.dispose();
    _zoom.dispose();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  // ---- Chapters ----

  void _showChapter(ReaderChapter chapter, {bool initial = false}) {
    final hostChanged = chapter.host != _chapter?.host;
    _partsGeneration++;
    _parts = chapter.parts == null
        ? null
        : ChapterPartPages(parts: chapter.parts!, currentPages: chapter.pages);
    _resumeIndex = null;
    _listed = (next: null, prev: null);
    void apply() {
      _chapter = chapter;
      _layout = VerticalLayout([
        for (final page in chapter.pages) aspectHintFor(page),
      ]);
      _page = 0;
      _pendingUrl = null;
      _pendingFailed = false;
      _zoom.value = Matrix4.identity();
      _zoomed = false;
    }

    _pendingTimer?.cancel();
    if (initial) {
      apply();
    } else {
      final old = _pager;
      setState(() {
        apply();
        _pager = PageController();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    if (hostChanged) unawaited(_loadSiteMode(chapter.host));
    unawaited(_resume(chapter));
    unawaited(_loadListedNeighbours(chapter));
    if (_parts != null) unawaited(_loadParts(_partsGeneration));
  }

  /// Loads the other parts of a split chapter off screen, one at a time,
  /// and adds their pages in order.
  Future<void> _loadParts(int generation) async {
    final parts = _parts;
    if (parts == null) return;
    final analyzer = ref.read(pageAnalyzerProvider);
    for (final n in parts.loadOrder) {
      final url = Uri.tryParse(parts.parts.urls[n - 1]);
      PageAnalysis? analysis;
      if (url != null) {
        try {
          analysis = await analyzer.analyze(
            url,
            userAgent: widget.request.userAgent,
          );
        } on Object {
          analysis = null;
        }
      }
      if (!mounted || generation != _partsGeneration) return;
      _applyParts(parts.add(n, analysis?.extraction?.pages ?? const []));
    }
  }

  /// Shows the parts loaded so far; [shift] pages were added before the
  /// page being read, so the view moves with them.
  void _applyParts(int shift) {
    final chapter = _chapter;
    final parts = _parts;
    if (chapter == null || parts == null) return;
    final known = <String, double>{
      for (var i = 0; i < chapter.pages.length && i < _layout.length; i++)
        chapter.pages[i].url: _layout.aspects[i],
    };
    final next = chapter.withPages(parts.pages);
    setState(() {
      _chapter = next;
      _layout = VerticalLayout([
        for (final page in next.pages) known[page.url] ?? aspectHintFor(page),
      ]);
    });
    final resume = _resumeIndex;
    if (resume != null && resume < next.pages.length) {
      _resumeIndex = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(resume));
    } else if (shift > 0) {
      final target = _page + shift;
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(target));
    }
  }

  Future<void> _loadListedNeighbours(ReaderChapter chapter) async {
    if (chapter.titleName.isEmpty) return;
    final entry = await _library
        .watchTitle(chapter.host, chapter.titleName)
        .first;
    if (entry == null || !mounted) return;
    final chapters = await _library.watchChapters(entry.id).first;
    if (!mounted || _chapter?.url != chapter.url) return;
    setState(() {
      _listed = neighbourChapters(
        [
          for (final listed in chapters)
            (url: listed.url, number: listed.number),
        ],
        currentUrl: chapter.progressUrl,
        currentNumber: chapter.chapterNumber,
      );
    });
  }

  /// Pages that appeared after the reader opened (lazy loading).
  void _updatePages(ReaderChapter chapter) {
    final parts = _parts;
    if (parts != null) {
      _applyParts(parts.add(parts.parts.current, chapter.pages));
      return;
    }
    setState(() {
      final aspects = [
        for (var i = 0; i < chapter.pages.length; i++)
          i < _layout.length
              ? _layout.aspects[i]
              : aspectHintFor(chapter.pages[i]),
      ];
      _layout = VerticalLayout(aspects);
      _chapter = chapter;
    });
  }

  Future<void> _loadSiteMode(String host) async {
    final stored = await ref
        .read(browserSettingsRepositoryProvider)
        .siteReadingMode(host);
    if (!mounted || stored == null) return;
    final mode = ReadingMode.fromWire(stored);
    if (mode != _mode) _setMode(mode, remember: false);
  }

  Future<void> _resume(ReaderChapter chapter) async {
    if (widget.request.isPrivate) return;
    final saved = await ref
        .read(readingProgressRepositoryProvider)
        .find(chapter.progressUrl);
    if (!mounted || saved == null || _chapter?.url != chapter.url) return;
    // A split chapter may not have loaded that far yet.
    if (saved.pageIndex >= (_chapter?.pages.length ?? 0) && _parts != null) {
      _resumeIndex = saved.pageIndex;
      return;
    }
    final index = saved.pageIndex.clamp(0, chapter.pages.length - 1);
    if (index > 0 && _page == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(index));
    }
  }

  void _goToChapter(String url) {
    _saveNow();
    _pendingTimer?.cancel();
    setState(() {
      _pendingUrl = url;
      _pendingFailed = false;
      _controls = false;
    });
    ref
        .read(openUrlRequestsProvider.notifier)
        .post(OpenUrlRequest(url, isPrivate: widget.request.isPrivate));
    _pendingTimer = Timer(chapterLoadTimeout, () {
      if (mounted) setState(() => _pendingFailed = true);
    });
  }

  /// Presses the page's own next / previous chapter button (pages that
  /// have no link), then waits for the chapter it opens.
  void _pressChapterButton({required bool next}) {
    _saveNow();
    _pendingTimer?.cancel();
    setState(() {
      _pendingUrl = _pressedButton;
      _pendingFailed = false;
      _controls = false;
    });
    unawaited(
      ref
          .read(tabEnginesProvider)
          .sendCommand(
            _tabId,
            next ? EngineCommand.clickNext : EngineCommand.clickPrev,
          ),
    );
    _pendingTimer = Timer(chapterLoadTimeout, () {
      if (mounted) setState(() => _pendingFailed = true);
    });
  }

  /// What "next" (or "previous") does here: the page's link, else the
  /// library's chapter list, else the page's own button. Null when there
  /// is nothing to go to.
  VoidCallback? _chapterAction(ReaderChapter chapter, {required bool next}) {
    final url = next
        ? chapter.nextUrl ?? _listed.next
        : chapter.prevUrl ?? _listed.prev;
    if (url != null) return () => _goToChapter(url);
    if (next ? chapter.nextClick : chapter.prevClick) {
      return () => _pressChapterButton(next: next);
    }
    return null;
  }

  void _cancelPending() {
    _pendingTimer?.cancel();
    setState(() {
      _pendingUrl = null;
      _pendingFailed = false;
    });
  }

  void _onAnalysis(PageAnalysis? analysis) {
    final current = _chapter;
    final next = chapterAfterUpdate(
      current: current,
      pendingUrl: _pendingUrl,
      analysis: analysis,
    );
    if (next == null) return;
    if (current != null && next.url == current.url) {
      _updatePages(next);
    } else {
      _showChapter(next);
    }
  }

  void _openOriginal() => Navigator.of(context).pop();

  // ---- Position ----

  int get _pageCount => _chapter?.pages.length ?? 0;

  void _onVerticalScroll() {
    if (!_scroll.hasClients || _width == 0) return;
    final probe = _scroll.offset + _height * 0.3;
    final page = _layout.pageAt(probe, _width);
    if (page != _page) _setPage(page);
  }

  void _setPage(int page) {
    setState(() => _page = page);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _saveNow);
  }

  void _saveNow() {
    _saveTimer?.cancel();
    final chapter = _chapter;
    if (chapter == null || widget.request.isPrivate) return;
    final pageIndex = _page.clamp(0, chapter.pages.length - 1);
    unawaited(
      _progress.save(
        chapterUrl: chapter.progressUrl,
        host: chapter.host,
        pageIndex: pageIndex,
        pageCount: chapter.pages.length,
        titleName: chapter.titleName,
        chapterLabel: chapter.chapterLabel,
      ),
    );
    unawaited(_library.recordReading(_readingOf(chapter, pageIndex)));
  }

  ChapterReading _readingOf(ReaderChapter chapter, int pageIndex) => (
    host: chapter.host,
    titleName: chapter.titleName,
    chapterUrl: chapter.progressUrl,
    chapterLabel: chapter.chapterLabel,
    chapterNumber: chapter.chapterNumber,
    pageIndex: pageIndex,
    pageCount: chapter.pages.length,
    nextUrl: chapter.nextUrl,
    titleUrl: chapter.chapterListUrl,
  );

  Future<void> _addToLibrary(ReaderChapter chapter) async {
    await _library.add(
      name: chapter.titleName,
      host: chapter.host,
      titleUrl: chapter.chapterListUrl,
    );
    await _library.recordReading(
      _readingOf(chapter, _page.clamp(0, chapter.pages.length - 1)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added ${chapter.titleName} to Reading'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _jumpTo(int index) {
    if (_mode.isPaged) {
      if (_pager.hasClients) _pager.jumpToPage(index);
    } else if (_scroll.hasClients && _width > 0) {
      _scroll.jumpTo(
        _layout
            .offsetOf(index, _width)
            .clamp(0.0, _scroll.position.maxScrollExtent),
      );
    }
    _setPage(index);
  }

  void _onAspect(int index, double aspect) {
    if (!mounted || _width == 0) return;
    final delta = _layout.update(index, aspect, _width);
    if (delta == 0) return;
    // A page above the one being read grew or shrank: keep the view still.
    if (index < _page && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.offset + delta);
    }
    setState(() {});
  }

  // ---- Mode and gestures ----

  void _setMode(ReadingMode mode, {bool remember = true}) {
    final page = _page;
    setState(() {
      _mode = mode;
      _zoom.value = Matrix4.identity();
      _zoomed = false;
    });
    final old = _pager;
    _pager = PageController(initialPage: page);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.dispose();
      if (!mode.isPaged) _jumpTo(page);
    });
    final host = _chapter?.host;
    if (remember && host != null && !widget.request.isPrivate) {
      unawaited(
        ref
            .read(browserSettingsRepositoryProvider)
            .setSiteReadingMode(host, mode.wireName),
      );
    }
  }

  void _toggleControls() {
    setState(() => _controls = !_controls);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        _controls ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
  }

  void _onTap(TapUpDetails details) {
    if (_pendingUrl != null) return;
    final position = details.localPosition;
    if (_mode.isPaged) {
      final third = _width / 3;
      if (position.dx > third && position.dx < third * 2) {
        _toggleControls();
        return;
      }
      final forward =
          (position.dx >= third * 2) == (_mode == ReadingMode.pagedLtr);
      unawaited(
        forward
            ? _pager.nextPage(duration: Motion.short, curve: Motion.standard)
            : _pager.previousPage(
                duration: Motion.short,
                curve: Motion.standard,
              ),
      );
      return;
    }
    final third = _height / 3;
    if (_zoomed || (position.dy > third && position.dy < third * 2)) {
      _toggleControls();
      return;
    }
    final down = position.dy >= third * 2;
    final target = (_scroll.offset + (down ? 1 : -1) * _height * 0.8).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    unawaited(
      _scroll.animateTo(
        target,
        duration: Motion.of(context, Motion.medium),
        curve: Motion.standard,
      ),
    );
  }

  void _onZoomEnd(ScaleEndDetails _) {
    final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
    if (!zoomed) _zoom.value = Matrix4.identity();
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  Future<void> _openSettings(ReaderBackground background) => showReaderSettings(
    context,
    mode: _mode,
    background: background,
    onModeChanged: _setMode,
    onBackgroundChanged: (value) => unawaited(
      ref
          .read(browserSettingsRepositoryProvider)
          .setReaderBackground(value.wireName),
    ),
    onOpenOriginal: _openOriginal,
  );

  // ---- Build ----

  ImageProvider _imageFor(ChapterPage page, int attempt) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ResizeImage(
      ChapterPageImage(
        url: page.url,
        referer: _chapter!.url,
        userAgent: widget.request.userAgent,
        fetch: ref.read(pageImageFetcherProvider),
        attempt: attempt,
      ),
      width: (_width * dpr).round().clamp(1, 4096),
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
  }

  Widget _end(ReaderChapter chapter) => EndOfChapter(
    chapter: chapter,
    onNext: _chapterAction(chapter, next: true),
    onPrevious: _chapterAction(chapter, next: false),
    onBackToPage: _openOriginal,
  );

  Widget _vertical(ReaderChapter chapter, ReaderBackground background) {
    return InteractiveViewer(
      transformationController: _zoom,
      minScale: 1,
      maxScale: 4,
      panEnabled: _zoomed,
      onInteractionEnd: _onZoomEnd,
      child: ListView.builder(
        key: ValueKey('vertical:${chapter.url}'),
        controller: _scroll,
        physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
        padding: EdgeInsets.zero,
        // Keep a few pages decoded ahead, not the whole chapter.
        scrollCacheExtent: const ScrollCacheExtent.viewport(2),
        itemCount: chapter.pages.length + 1,
        itemBuilder: (context, index) {
          if (index == chapter.pages.length) {
            return SizedBox(height: _height * 0.75, child: _end(chapter));
          }
          final page = chapter.pages[index];
          return SizedBox(
            height: _layout.heightOf(index, _width),
            child: ReaderPage(
              key: ValueKey(page.url),
              index: index,
              image: (attempt) => _imageFor(page, attempt),
              fit: BoxFit.fitWidth,
              light: background.isLight,
              onOpenOriginal: _openOriginal,
              onAspect: (aspect) => _onAspect(index, aspect),
            ),
          );
        },
      ),
    );
  }

  Widget _paged(ReaderChapter chapter, ReaderBackground background) {
    return PageView.builder(
      key: ValueKey('paged:${chapter.url}:${_mode.name}'),
      controller: _pager,
      reverse: _mode == ReadingMode.pagedRtl,
      itemCount: chapter.pages.length + 1,
      onPageChanged: (index) {
        if (index < chapter.pages.length) _setPage(index);
      },
      itemBuilder: (context, index) {
        if (index == chapter.pages.length) return _end(chapter);
        final page = chapter.pages[index];
        return InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: ReaderPage(
            key: ValueKey(page.url),
            index: index,
            image: (attempt) => _imageFor(page, attempt),
            fit: BoxFit.contain,
            light: background.isLight,
            onOpenOriginal: _openOriginal,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      engineResultsProvider.select((all) => all[_tabId]?.analysis),
      (_, analysis) => _onAnalysis(analysis),
    );
    final background = ReaderBackground.fromWire(
      ref.watch(readerBackgroundProvider).value,
    );
    final chapter = _chapter;

    return Theme(
      data: AppTheme.dark(),
      child: Scaffold(
        backgroundColor: background.color,
        body: chapter == null
            ? SafeArea(
                child: Column(
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: IconButton(
                        tooltip: 'Close reader',
                        onPressed: _openOriginal,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                    Expanded(
                      child: EmptyState(
                        icon: Icons.menu_book_outlined,
                        title: 'No pages to read here',
                        message:
                            'The page has no chapter images the reader can '
                            'show.',
                        actionLabel: 'Back to page',
                        onAction: _openOriginal,
                      ),
                    ),
                  ],
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  _width = constraints.maxWidth;
                  _height = constraints.maxHeight;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: _onTap,
                          child: _mode.isPaged
                              ? _paged(chapter, background)
                              : _vertical(chapter, background),
                        ),
                      ),
                      Positioned.fill(
                        child: _ReaderControls(
                          visible: _controls && _pendingUrl == null,
                          chapter: chapter,
                          mode: _mode,
                          page: _page,
                          pageCount: _pageCount,
                          onClose: _openOriginal,
                          inLibrary:
                              chapter.titleName.isEmpty ||
                                  widget.request.isPrivate
                              ? null
                              : ref
                                        .watch(
                                          libraryEntryProvider((
                                            host: chapter.host,
                                            name: chapter.titleName,
                                          )),
                                        )
                                        .value !=
                                    null,
                          onAddToLibrary: () => _addToLibrary(chapter),
                          onSettings: () => _openSettings(background),
                          onSeek: _jumpTo,
                          onNext: _chapterAction(chapter, next: true),
                          onPrevious: _chapterAction(chapter, next: false),
                        ),
                      ),
                      if (_pendingUrl != null)
                        _ChapterLoading(
                          failed: _pendingFailed,
                          onCancel: _cancelPending,
                          onOpenPage: _openOriginal,
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _ReaderControls extends StatelessWidget {
  const _ReaderControls({
    required this.visible,
    required this.chapter,
    required this.mode,
    required this.page,
    required this.pageCount,
    required this.onClose,
    required this.inLibrary,
    required this.onAddToLibrary,
    required this.onSettings,
    required this.onSeek,
    required this.onNext,
    required this.onPrevious,
  });

  final bool visible;
  final ReaderChapter chapter;
  final ReadingMode mode;
  final int page;
  final int pageCount;
  final VoidCallback onClose;

  /// Null when the title is unknown (or in private tabs).
  final bool? inLibrary;
  final VoidCallback onAddToLibrary;
  final VoidCallback onSettings;
  final ValueChanged<int> onSeek;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = Motion.of(context, Motion.medium);
    final bar = colors.surfaceContainer.withValues(alpha: 0.94);

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, -1),
              duration: duration,
              curve: Motion.standard,
              child: Material(
                color: bar,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.xs,
                      vertical: Spacing.xs,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Close reader',
                          onPressed: onClose,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(width: Spacing.xs),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                chapter.heading,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(
                                chapter.subheading,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (inLibrary != null)
                          IconButton(
                            tooltip: inLibrary!
                                ? 'In your library'
                                : 'Add to library',
                            onPressed: inLibrary! ? null : onAddToLibrary,
                            icon: Icon(
                              inLibrary!
                                  ? Icons.library_add_check_rounded
                                  : Icons.library_add_outlined,
                              color: inLibrary! ? colors.primary : null,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Reader settings',
                          onPressed: onSettings,
                          icon: const Icon(Icons.tune_rounded),
                        ),
                      ],
                    ),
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
              offset: visible ? Offset.zero : const Offset(0, 1),
              duration: duration,
              curve: Motion.standard,
              child: Material(
                color: bar,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.xs,
                      Spacing.xs,
                      Spacing.xs,
                      Spacing.sm,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Previous chapter',
                          onPressed: onPrevious,
                          icon: const Icon(Icons.skip_previous_rounded),
                        ),
                        Expanded(
                          child: pageCount < 2
                              ? const SizedBox.shrink()
                              : Directionality(
                                  textDirection: mode == ReadingMode.pagedRtl
                                      ? TextDirection.rtl
                                      : TextDirection.ltr,
                                  child: Slider(
                                    value: page
                                        .clamp(0, pageCount - 1)
                                        .toDouble(),
                                    max: (pageCount - 1).toDouble(),
                                    divisions: pageCount - 1,
                                    label: '${page + 1}',
                                    onChanged: (value) => onSeek(value.round()),
                                  ),
                                ),
                        ),
                        Text(
                          '${page + 1} / $pageCount',
                          style: theme.textTheme.labelLarge,
                        ),
                        IconButton(
                          tooltip: 'Next chapter',
                          onPressed: onNext,
                          icon: const Icon(Icons.skip_next_rounded),
                        ),
                      ],
                    ),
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

class _ChapterLoading extends StatelessWidget {
  const _ChapterLoading({
    required this.failed,
    required this.onCancel,
    required this.onOpenPage,
  });

  final bool failed;
  final VoidCallback onCancel;
  final VoidCallback onOpenPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xCC000000),
        child: Center(
          child: Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.sheet),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Spacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (failed)
                    Icon(
                      Icons.search_off_rounded,
                      size: 36,
                      color: theme.colorScheme.primary,
                    )
                  else
                    const CircularProgressIndicator(),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    failed
                        ? "Couldn't find that chapter's pages"
                        : 'Loading chapter…',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: Spacing.lg),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: onCancel,
                        child: const Text('Stay here'),
                      ),
                      if (failed) ...[
                        const SizedBox(width: Spacing.sm),
                        FilledButton(
                          onPressed: onOpenPage,
                          child: const Text('Open page'),
                        ),
                      ],
                    ],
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
