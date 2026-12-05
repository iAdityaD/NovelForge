import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/images/chapter_page_image.dart';
import '../../core/images/page_image_fetcher.dart';
import '../../core/library/library_status.dart';
import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/reader_request.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/reader_prefs_repository.dart';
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
import 'state/reader_settings.dart';
import 'state/reading_mode.dart';
import 'state/spreads.dart';
import 'state/tap_zones.dart';
import 'state/vertical_layout.dart';
import 'widgets/end_of_chapter.dart';
import 'widgets/reader_overlay.dart';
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

/// Auto-scroll speed at 1×, in logical pixels per second.
const double autoScrollPixelsPerSecond = 60;

/// Auto page turn interval at 1×.
const Duration autoTurnInterval = Duration(seconds: 6);

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with SingleTickerProviderStateMixin {
  ReaderChapter? _chapter;
  VerticalLayout _layout = VerticalLayout(const []);
  int _page = 0;
  bool _controls = false;

  /// Settings in use, and the parts they come from.
  ReaderSettings _settings = const ReaderSettings();
  ReadingMode? _siteMode;
  ReaderSettings? _appliedOrientationFrom;

  /// Hide the controls when the user next scrolls or turns a page.
  bool _hideOnMove = false;

  /// Auto-scroll / auto page turn.
  Ticker? _ticker;
  bool _playing = false;
  Duration _lastTick = Duration.zero;
  Duration _sinceTurn = Duration.zero;

  /// "Next in N" at the end of a chapter.
  int? _autoNextLeft;
  Timer? _autoNextTimer;
  bool _autoNextDismissed = false;
  bool _atEnd = false;

  /// Chapter the user asked for, until its pages arrive.
  String? _pendingUrl;
  bool _pendingFailed = false;
  Timer? _pendingTimer;
  Timer? _saveTimer;

  /// Asks the page to load pages it has not created yet (v7) while the
  /// reader is open, until none are pending or nothing more arrives.
  Timer? _pendingPump;
  int _pumpsWithoutProgress = 0;
  int _lastPendingTotal = -1;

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
  final TransformationController _pageZoom = TransformationController();
  final ScrollController _sideways = ScrollController();
  Offset? _doubleTapAt;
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
    _pendingPump = Timer.periodic(pendingPumpInterval, (_) => _pumpPending());
  }

  /// How often the reader asks the page for the next pending page.
  static const Duration pendingPumpInterval = Duration(milliseconds: 700);

  /// Stops asking after this many asks with no new page.
  static const int maxPumpsWithoutProgress = 15;

  int get _pendingPages {
    final analysis = ref.read(engineResultsProvider)[_tabId]?.analysis;
    final extraction = analysis?.extraction;
    if (analysis == null ||
        extraction == null ||
        analysis.url != _chapter?.url) {
      return 0;
    }
    return pendingAfterMerge(
      shown: _pageCount,
      latestPages: extraction.pages.length,
      latestPending: extraction.pendingCount,
    );
  }

  void _pumpPending() {
    final pending = _pendingPages;
    if (pending == 0) {
      _pumpsWithoutProgress = 0;
      return;
    }
    final total = _pageCount * 10000 + pending;
    if (total == _lastPendingTotal) {
      if (++_pumpsWithoutProgress > maxPumpsWithoutProgress) return;
    } else {
      _pumpsWithoutProgress = 0;
      _lastPendingTotal = total;
    }
    unawaited(
      ref
          .read(tabEnginesProvider)
          .sendCommand(_tabId, EngineCommand.loadPending),
    );
  }

  @override
  void dispose() {
    _saveNow();
    _pendingTimer?.cancel();
    _pendingPump?.cancel();
    _saveTimer?.cancel();
    _autoNextTimer?.cancel();
    _ticker?.dispose();
    _scroll.dispose();
    _pager.dispose();
    _zoom.dispose();
    _pageZoom.dispose();
    _sideways.dispose();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    if (_appliedOrientationFrom?.orientation != null) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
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
      _pageZoom.value = Matrix4.identity();
      _zoomed = false;
      _controls = _settings.hideControls.shownOnLoad;
      _hideOnMove =
          _settings.hideControls == HideControls.onMove ||
          _settings.hideControls == HideControls.onFirstMove;
      _cancelAutoNext();
      _autoNextDismissed = false;
      _atEnd = false;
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
    _setSystemUi();
    if (_settings.autoPlay && !_settings.isPaged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_playing) _togglePlay();
      });
    }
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
  void _updatePages(ReaderChapter update) {
    final parts = _parts;
    if (parts != null) {
      _applyParts(parts.add(parts.parts.current, update.pages));
      return;
    }
    final shown = _chapter?.pages ?? const <ChapterPage>[];
    final chapter = update.withPages(mergePages(shown, update.pages));
    // Keep the size already measured for each page, by its URL, so pages
    // above the screen do not change height and move what is on it.
    final measured = {
      for (var i = 0; i < shown.length && i < _layout.length; i++)
        shown[i].url: _layout.aspects[i],
    };
    setState(() {
      _layout = VerticalLayout([
        for (final page in chapter.pages)
          measured[page.url] ?? aspectHintFor(page),
      ]);
      _chapter = chapter;
    });
  }

  Future<void> _loadSiteMode(String host) async {
    final stored = await ref
        .read(browserSettingsRepositoryProvider)
        .siteReadingMode(host);
    if (!mounted || stored == null) return;
    setState(() => _siteMode = ReadingMode.fromWire(stored));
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

  /// Width of a page in the long strip (the zoom setting) or on screen.
  /// On wide screens (tablets, landscape) 100% is a readable column, not
  /// the full width: at most 0.9 × the height, but never under 600.
  double get _pageWidth {
    if (_settings.isPaged) return _width;
    final column = min(_width, max(600.0, _height * 0.9));
    return column * _settings.zoom;
  }

  void _onVerticalScroll() {
    if (!_scroll.hasClients || _width == 0) return;
    final probe = _scroll.offset + _height * 0.3;
    final page = _layout.pageAt(probe, _pageWidth);
    if (page != _page) _setPage(page);
    final position = _scroll.position;
    _setAtEnd(
      position.hasContentDimensions &&
          position.maxScrollExtent > 0 &&
          _scroll.offset >= position.maxScrollExtent - _height * 0.3,
    );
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
    if (_settings.isPaged) {
      if (_pager.hasClients) {
        _pager.jumpToPage(
          _settings.style == PageStyle.double ? spreadOf(index) : index,
        );
      }
    } else if (_scroll.hasClients && _width > 0) {
      _scroll.jumpTo(
        _layout
            .offsetOf(index, _pageWidth)
            .clamp(0.0, _scroll.position.maxScrollExtent),
      );
    }
    _setPage(index);
  }

  void _onAspect(int index, double aspect) {
    if (!mounted || _width == 0) return;
    final delta = _layout.update(index, aspect, _pageWidth);
    if (delta == 0) return;
    // A page above the one being read grew or shrank: keep the view still.
    if (index < _page && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.offset + delta);
    }
    setState(() {});
  }

  // ---- Settings ----

  String? get _seriesKey {
    final chapter = _chapter;
    if (chapter == null ||
        chapter.titleName.isEmpty ||
        widget.request.isPrivate) {
      return null;
    }
    return libraryTitleKey(chapter.host, chapter.titleName);
  }

  ReaderSettings _defaults() => ReaderSettings.fromJson(
    ref.watch(readerDefaultsProvider).value,
    fallback: ReaderSettings(
      background: ReaderBackground.fromWire(
        ref.watch(readerBackgroundProvider).value,
      ),
    ),
  );

  ReaderSettings? _seriesSettings(ReaderSettings defaults) {
    final key = _seriesKey;
    if (key == null) return null;
    final json = ref.watch(seriesReaderPrefsProvider(key)).value;
    return json == null
        ? null
        : ReaderSettings.fromJson(json, fallback: defaults);
  }

  /// Takes new settings during build: rebuilds the page controller when
  /// the layout changes, keeping the page being read.
  void _syncSettings(ReaderSettings next) {
    final previous = _settings;
    if (next == previous) return;
    _settings = next;
    _layout.gap = next.isPaged ? 0 : next.gap.toDouble();
    final layoutChanged =
        next.style != previous.style ||
        next.direction != previous.direction ||
        next.zoom != previous.zoom;
    if (layoutChanged) {
      final page = _page;
      final old = _pager;
      _zoom.value = Matrix4.identity();
      _pageZoom.value = Matrix4.identity();
      _zoomed = false;
      _pager = PageController(
        initialPage: next.style == PageStyle.double ? spreadOf(page) : page,
      );
      if (_playing) _stopPlay();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old.dispose();
        if (mounted && !next.isPaged) _jumpTo(page);
      });
    }
    if (next.orientation != previous.orientation ||
        _appliedOrientationFrom == null) {
      _appliedOrientationFrom = next;
      unawaited(
        SystemChrome.setPreferredOrientations(switch (next.orientation) {
          null => const [],
          ReaderOrientation.portrait => const [
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
          ],
          ReaderOrientation.landscape => const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ],
        }),
      );
    }
  }

  Future<void> _openSettings(ReaderSettings defaults) {
    final key = _seriesKey;
    final prefs = ref.read(readerPrefsRepositoryProvider);
    final chapter = _chapter;
    return showReaderSettings(
      context,
      seriesName: key == null ? null : chapter?.titleName,
      series: _seriesSettings(defaults),
      defaults: defaults,
      onSeriesChanged: (settings) {
        if (key != null) unawaited(prefs.setSeries(key, settings.toJson()));
      },
      onSeriesReset: () {
        if (key != null) unawaited(prefs.clearSeries(key));
      },
      onDefaultsChanged: (settings) =>
          unawaited(prefs.setDefaults(settings.toJson())),
      onOpenOriginal: _openOriginal,
    );
  }

  // ---- Controls ----

  void _setSystemUi() => unawaited(
    SystemChrome.setEnabledSystemUIMode(
      _controls ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    ),
  );

  void _setControls(bool visible) {
    if (visible == _controls) return;
    setState(() => _controls = visible);
    _setSystemUi();
  }

  void _toggleControls() {
    final show = !_controls;
    if (show && _settings.hideControls == HideControls.onMove) {
      _hideOnMove = true;
    }
    _setControls(show);
  }

  /// The user scrolled or turned a page.
  void _onUserMove() {
    if (_playing && _settings.isPaged == false) {
      // A drag takes over from auto-scroll.
      _stopPlay();
    }
    if (!_hideOnMove || !_controls) return;
    if (_settings.hideControls == HideControls.onFirstMove) {
      _hideOnMove = false;
    }
    _setControls(false);
  }

  void _onTap(TapUpDetails details) {
    if (_pendingUrl != null) return;
    final paged = _settings.isPaged;
    if (!paged && _zoomed) {
      _toggleControls();
      return;
    }
    final action = tapActionAt(
      details.localPosition,
      Size(_width, _height),
      zones: _settings.tapZones,
      verticalStrip: !paged || _settings.isVerticalPages,
      rtl: _settings.isRtl,
    );
    switch (action) {
      case TapAction.menu:
        _toggleControls();
      case TapAction.next:
        _step(forward: true);
      case TapAction.previous:
        _step(forward: false);
    }
  }

  /// One page (paged) or most of a screen (long strip) on or back.
  void _step({required bool forward}) {
    if (_settings.isPaged) {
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
    if (!_scroll.hasClients) return;
    final target = (_scroll.offset + (forward ? 1 : -1) * _height * 0.8).clamp(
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

  void _onDoubleTap() {
    final at = _doubleTapAt;
    final controller = _settings.isPaged ? _pageZoom : _zoom;
    final zoomed = controller.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed || at == null) {
      controller.value = Matrix4.identity();
    } else {
      const scale = 2.0;
      controller.value = Matrix4.identity()
        ..translateByDouble(-at.dx * (scale - 1), -at.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
    if (!_settings.isPaged) setState(() => _zoomed = !zoomed && at != null);
  }

  // ---- Auto-scroll and auto-next ----

  void _togglePlay() => _playing ? _stopPlay() : _startPlay();

  void _startPlay() {
    _lastTick = Duration.zero;
    _sinceTurn = Duration.zero;
    setState(() => _playing = true);
    final ticker = _ticker ??= createTicker(_onTick);
    if (!ticker.isActive) unawaited(ticker.start());
  }

  void _stopPlay() {
    if (_ticker?.isActive ?? false) _ticker!.stop();
    if (mounted) setState(() => _playing = false);
  }

  void _onTick(Duration elapsed) {
    final delta = elapsed - _lastTick;
    _lastTick = elapsed;
    if (_settings.isPaged) {
      _sinceTurn += delta;
      final interval = autoTurnInterval * (1 / _settings.playSpeed);
      if (_sinceTurn < interval) return;
      _sinceTurn = Duration.zero;
      if (!_pager.hasClients) return;
      final last = (_pager.page ?? 0).round() >= _pagedItemCount - 1;
      if (last) {
        _stopPlay();
      } else {
        _step(forward: true);
      }
      return;
    }
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final step =
        autoScrollPixelsPerSecond *
        _settings.playSpeed *
        delta.inMicroseconds /
        Duration.microsecondsPerSecond;
    final target = _scroll.offset + step;
    if (target >= position.maxScrollExtent) {
      _scroll.jumpTo(position.maxScrollExtent);
      _stopPlay();
    } else {
      _scroll.jumpTo(target);
    }
  }

  /// Items in the page view: pages or spreads, plus the end card.
  int get _pagedItemCount =>
      (_settings.style == PageStyle.double
          ? spreadCount(_pageCount)
          : _pageCount) +
      1;

  void _setAtEnd(bool atEnd) {
    if (atEnd == _atEnd) return;
    _atEnd = atEnd;
    if (!atEnd) {
      _cancelAutoNext();
      setState(() {});
      return;
    }
    final chapter = _chapter;
    final seconds = _settings.autoNextSeconds;
    final next = chapter == null ? null : _chapterAction(chapter, next: true);
    if (seconds <= 0 || next == null || _autoNextDismissed) return;
    setState(() => _autoNextLeft = seconds);
    _autoNextTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final left = (_autoNextLeft ?? 1) - 1;
      if (left <= 0) {
        _cancelAutoNext();
        next();
      } else {
        setState(() => _autoNextLeft = left);
      }
    });
  }

  void _cancelAutoNext() {
    _autoNextTimer?.cancel();
    _autoNextTimer = null;
    if (_autoNextLeft != null && mounted) {
      setState(() => _autoNextLeft = null);
    }
    _autoNextLeft = null;
  }

  // ---- Sheets ----

  Future<void> _openPageSheet() async {
    final count = _pageCount;
    if (count < 2) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) {
        var value = _page.toDouble();
        return StatefulBuilder(
          builder: (context, setSheetState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                0,
                Spacing.lg,
                Spacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Page ${value.round() + 1} of $count',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Directionality(
                    textDirection: _settings.isRtl
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: Slider(
                      value: value.clamp(0, count - 1),
                      max: (count - 1).toDouble(),
                      divisions: count - 1,
                      label: '${value.round() + 1}',
                      onChanged: (next) {
                        setSheetState(() => value = next);
                        _jumpTo(next.round());
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openChapterSheet(ReaderChapter chapter) async {
    if (chapter.titleName.isEmpty) return;
    final entry = await _library
        .watchTitle(chapter.host, chapter.titleName)
        .first;
    final chapters = entry == null
        ? const <({String url, String label})>[]
        : [
            for (final listed in await _library.watchChapters(entry.id).first)
              (url: listed.url, label: listed.label),
          ];
    if (!mounted) return;
    final current = chapter.progressUrl;
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          builder: (context, controller) => ListView(
            controller: controller,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.xl,
                  0,
                  Spacing.xl,
                  Spacing.sm,
                ),
                child: Text(
                  chapter.titleName,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (chapters.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Spacing.xl),
                  child: Text(
                    'Add the series to your library and open its page once '
                    'to pick chapters here.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              for (final listed in chapters)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: Spacing.xl,
                  ),
                  selected: listed.url == current,
                  title: Text(listed.label),
                  trailing: listed.url == current
                      ? const Icon(Icons.visibility_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, listed.url),
                ),
            ],
          ),
        );
      },
    );
    if (picked != null && picked != current) _goToChapter(picked);
  }

  // ---- Build ----

  ImageProvider _imageFor(ChapterPage page, int attempt, double width) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ResizeImage(
      ChapterPageImage(
        url: page.url,
        referer: _chapter!.url,
        userAgent: widget.request.userAgent,
        fetch: ref.read(pageImageFetcherProvider),
        attempt: attempt,
      ),
      width: (width * dpr).round().clamp(1, 4096),
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
  }

  Widget _end(ReaderChapter chapter) => EndOfChapter(
    chapter: chapter,
    onNext: _chapterAction(chapter, next: true),
    onPrevious: _chapterAction(chapter, next: false),
    onBackToPage: _openOriginal,
    loadingPages: _pendingPages,
  );

  Widget _strip(ReaderChapter chapter, ReaderBackground background) {
    final width = _pageWidth;
    Widget list = ListView.builder(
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
          height: _layout.heightOf(index, width),
          child: Padding(
            padding: EdgeInsets.only(bottom: _layout.gap),
            child: ReaderPage(
              key: ValueKey(page.url),
              index: index,
              image: (attempt) => _imageFor(page, attempt, width),
              fit: BoxFit.fitWidth,
              light: background.isLight,
              onOpenOriginal: _openOriginal,
              onAspect: (aspect) => _onAspect(index, aspect),
            ),
          ),
        );
      },
    );
    if (width < _width) {
      list = Center(
        child: SizedBox(width: width, child: list),
      );
    } else if (width > _width) {
      list = SingleChildScrollView(
        controller: _sideways,
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: width, height: _height, child: list),
      );
    }
    return InteractiveViewer(
      transformationController: _zoom,
      minScale: 1,
      maxScale: 4,
      scaleEnabled: _settings.pinchToZoom,
      panEnabled: _zoomed,
      onInteractionEnd: _onZoomEnd,
      child: list,
    );
  }

  Widget _pageImage(
    ChapterPage page,
    int index,
    ReaderBackground background,
    double width,
  ) => ReaderPage(
    key: ValueKey(page.url),
    index: index,
    image: (attempt) => _imageFor(page, attempt, width),
    fit: BoxFit.contain,
    light: background.isLight,
    onOpenOriginal: _openOriginal,
  );

  Widget _paged(ReaderChapter chapter, ReaderBackground background) {
    final spreads = _settings.style == PageStyle.double;
    final count = _pagedItemCount;
    return PageView.builder(
      key: ValueKey(
        'paged:${chapter.url}:${_settings.style.name}:'
        '${_settings.direction.name}',
      ),
      controller: _pager,
      scrollDirection: _settings.isVerticalPages
          ? Axis.vertical
          : Axis.horizontal,
      reverse: _settings.isRtl,
      itemCount: count,
      onPageChanged: (index) {
        _pageZoom.value = Matrix4.identity();
        _setAtEnd(index == count - 1);
        if (index == count - 1) return;
        _setPage(spreads ? index * 2 : index);
      },
      itemBuilder: (context, index) {
        if (index == count - 1) return _end(chapter);
        final Widget content;
        if (spreads) {
          final pages = pagesOfSpread(index, chapter.pages.length);
          final ordered = _settings.isRtl ? pages.reversed : pages;
          content = Row(
            children: [
              for (final page in ordered)
                Expanded(
                  child: _pageImage(
                    chapter.pages[page],
                    page,
                    background,
                    _width / 2,
                  ),
                ),
            ],
          );
        } else {
          content = _pageImage(chapter.pages[index], index, background, _width);
        }
        return InteractiveViewer(
          transformationController: _pageZoom,
          minScale: 1,
          maxScale: 4,
          scaleEnabled: _settings.pinchToZoom,
          child: content,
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
    final defaults = _defaults();
    _syncSettings(
      effectiveSettings(
        defaults: defaults,
        series: _seriesSettings(defaults),
        siteMode: _siteMode,
      ),
    );
    final settings = _settings;
    final background = settings.background;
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
                  final next = _chapterAction(chapter, next: true);
                  final count = _pageCount;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: NotificationListener<UserScrollNotification>(
                          onNotification: (notification) {
                            if (notification.direction !=
                                ScrollDirection.idle) {
                              _onUserMove();
                            }
                            return false;
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: _onTap,
                            onDoubleTapDown: settings.doubleTapToZoom
                                ? (details) =>
                                      _doubleTapAt = details.localPosition
                                : null,
                            onDoubleTap: settings.doubleTapToZoom
                                ? _onDoubleTap
                                : null,
                            child: settings.isPaged
                                ? _paged(chapter, background)
                                : _strip(chapter, background),
                          ),
                        ),
                      ),
                      if (settings.progressSize > 0 && count > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: ReadingProgressLine(
                            fraction: (_page + 1) / count,
                            height: settings.progressSize.toDouble(),
                            rtl: settings.isRtl,
                          ),
                        ),
                      Positioned.fill(
                        child: ReaderOverlay(
                          visible: _controls && _pendingUrl == null,
                          chapter: chapter,
                          page: _page,
                          pageCount: count,
                          playing: _playing,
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
                          onClose: _openOriginal,
                          onChapterTap: () =>
                              unawaited(_openChapterSheet(chapter)),
                          onPageTap: () => unawaited(_openPageSheet()),
                          onAddToLibrary: () => _addToLibrary(chapter),
                          onSettings: () => _openSettings(defaults),
                          onPlay: _togglePlay,
                          onNext: next,
                          onPrevious: _chapterAction(chapter, next: false),
                        ),
                      ),
                      if (_autoNextLeft case final left?
                          when next != null && _pendingUrl == null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: _height * 0.18,
                          child: AutoNextPrompt(
                            secondsLeft: left,
                            onNow: () {
                              _cancelAutoNext();
                              next();
                            },
                            onHide: () {
                              _autoNextDismissed = true;
                              _cancelAutoNext();
                            },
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
