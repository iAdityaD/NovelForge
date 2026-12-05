import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/library/library_status.dart';
import '../../core/navigation/library_hooks.dart';
import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/reader_request.dart';
import '../../core/navigation/routes.dart';
import '../../core/navigation/site_rule_hooks.dart';
import '../../core/url/address_input.dart';
import '../../core/url/search_engine.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/ad_block_repository.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/history_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/reading_progress_repository.dart';
import '../../data/repositories/shortcut_repository.dart';
import '../../engine_host/adblock/ad_blocker.dart';
import '../../engine_host/adblock/blocked_log.dart';
import '../../engine_host/adblock/navigation_guard.dart';
import '../../engine_host/adblock/site_domain.dart';
import '../../engine_host/bridge/engine_models.dart';
import '../../engine_host/dev_tools/page_capture.dart';
import '../../engine_host/engine_results.dart';
import '../../engine_host/page_analyzer.dart';
import '../../engine_host/reader_offer.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import 'screens/address_screen.dart';
import 'screens/tab_switcher_screen.dart';
import 'state/browser_tab.dart';
import 'state/desktop_mode.dart';
import 'state/full_chapter_list.dart';
import 'state/series_action.dart';
import 'state/site_data.dart';
import 'state/tabs_controller.dart';
import 'state/visited_sites.dart';
import 'state/web_view_registry.dart';
import 'state/web_views_enabled.dart';
import 'widgets/blocked_prompt.dart';
import 'widgets/blocked_sheet.dart';
import 'widgets/browser_header.dart';
import 'widgets/chapter_sheet.dart';
import 'widgets/home_menu_sheet.dart';
import 'widgets/link_sheet.dart';
import 'widgets/page_sheet.dart';
import 'widgets/reader_chip.dart';
import 'widgets/shortcuts_editor.dart';
import 'widgets/start_page.dart';
import 'widgets/tab_web_view.dart';

/// The browser: the active tab's page under the browsing header (UI_UX.md,
/// Browser). Only the active tab's WebView widget is built; the others stay
/// alive natively (see WebViewRegistry).
class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  bool _barVisible = true;

  /// Page whose Reader chip the user swiped away.
  String? _dismissedOfferUrl;

  /// While the reader is on screen, auto reader mode stays quiet (the
  /// reader loads next chapters in this tab itself).
  bool _readerOpen = false;

  /// Page the reader was opened for on its own, so it opens once per page.
  String? _autoOpenedUrl;

  /// A "Recently read" chapter loading in the tab; the reader opens as soon
  /// as the engine finds its pages.
  String? _readerWhenReadyUrl;

  /// Tab and page the "Fix this page" picker is running on.
  ({String tabId, String url})? _picker;

  TabsController get _tabs => ref.read(tabsControllerProvider.notifier);
  WebViewRegistry get _registry => ref.read(webViewRegistryProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _tabs.restoreSession();
      _consumeOpenUrlRequest();
      unawaited(_startAdBlocker());
    });
  }

  void _consumeOpenUrlRequest() {
    if (!mounted) return;
    final request = ref.read(openUrlRequestsProvider.notifier).take();
    if (request == null) return;
    final active = ref.read(tabsControllerProvider).activeTab;
    if (request.inNewTab ||
        active == null ||
        active.isPrivate != request.isPrivate) {
      _tabs.openTab(url: request.url, isPrivate: request.isPrivate);
    } else {
      _load(active, request.url);
    }
  }

  void _load(BrowserTab tab, String url) {
    if (url.isEmpty) return;
    _readerWhenReadyUrl = null;
    final controller = _registry.controllerFor(tab.id);
    _tabs.navigate(tab.id, url);
    // A tab sent home keeps its WebView, so load into it directly.
    if (controller != null) {
      unawaited(controller.loadUrl(urlRequest: URLRequest(url: WebUri(url))));
    }
    setState(() => _barVisible = true);
  }

  Future<void> _openAddress(BrowserTab tab) async {
    final text = await Navigator.of(context, rootNavigator: true).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AddressScreen(initialText: tab.url),
      ),
    );
    if (text == null || !mounted) return;
    final current = ref.read(tabsControllerProvider).activeTab;
    if (current == null) return;
    final engine =
        ref.read(searchEngineProvider).value ?? SearchEngine.duckDuckGo;
    _load(current, resolveAddressInput(text, searchUrl: engine.searchUrl));
  }

  Future<void> _openTabSwitcher(BrowserTab tab) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          builder: (_) => TabSwitcherScreen(showPrivate: tab.isPrivate),
        ),
      );

  Future<void> _openPageSheet(BrowserTab tab, {required int tabCount}) async {
    final manual = manualReaderOfferFor(
      ref.read(engineResultsProvider)[tab.id],
    );
    final engineState = ref.read(engineResultsProvider)[tab.id];
    final libraryName =
        _titlePageInfo(engineState)?.name ??
        engineState?.analysis?.extraction?.titleName;
    final action = await showPageSheet(
      context,
      tab,
      tabCount: tabCount,
      readerSummary: manual == null ? null : _readerSummary(manual),
      libraryName: tab.isPrivate ? null : libraryName,
      onDesktopModeChanged: (enabled) =>
          _tabs.setDesktopMode(tab.id, enabled: enabled),
    );
    if (!mounted) return;
    final controller = _registry.controllerFor(tab.id);
    switch (action) {
      case PageAction.reload:
        await controller?.reload();
      case PageAction.stop:
        await controller?.stopLoading();
        _tabs.onLoadStopped(tab.id);
      case PageAction.share:
        await SharePlus.instance.share(
          ShareParams(uri: Uri.tryParse(tab.url), subject: tab.title),
        );
      case PageAction.readerMode:
        _openReader(tab);
      case PageAction.openExternal:
        await _openExternally(tab.url);
      case PageAction.tabs:
        await _openTabSwitcher(tab);
      case PageAction.newTab:
        _tabs.openTab();
      case PageAction.newPrivateTab:
        _tabs.openTab(isPrivate: true);
      case PageAction.menu:
        await _openHomeMenu();
      case PageAction.addToLibrary:
        await _addToLibrary(tab);
      case PageAction.addShortcut:
        await _addShortcut(tab.url);
      case PageAction.openInLibrary:
        await _showLibraryTitle(tab);
      case PageAction.engineDetails:
        _showEngineDetails(tab);
      case PageAction.fixPage:
        _startPicker(tab);
      case PageAction.savePageForTesting:
        await _savePageForTesting(tab);
      case PageAction.recentReadLimit:
        await _setRecentReadLimit();
      case PageAction.blockedList:
        ref.read(blockedLogProvider.notifier).flush();
        await showBlockedSheet(
          context,
          tabId: tab.id,
          host: displayHost(tab.url),
          onAllow: (navigation) => unawaited(_allowNavigation(tab, navigation)),
        );
      case PageAction.adBlockSettings:
        await context.push(AppRoutes.adBlocker);
      case PageAction.clearRecentlyRead:
        await _clearRecentlyRead();
      case PageAction.clearHistory:
        await _clearHistory();
      case PageAction.clearSiteData:
        await _clearSiteData();
      case null:
        break;
    }
  }

  static String _readerSummary(ReaderOffer offer) => offer.pageCount > 0
      ? '${offer.pageCount} ${offer.pageCount == 1 ? 'page' : 'pages'} found'
      : 'Chapter text found';

  /// The reader toggle: opens what the engine found on this page, even when
  /// it was not sure enough to offer it on its own.
  void _openReader(BrowserTab tab) {
    final offer = manualReaderOfferFor(ref.read(engineResultsProvider)[tab.id]);
    if (offer == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            persist: false,
            behavior: SnackBarBehavior.floating,
            content: const Text('No chapter found on this page yet'),
            action: ref.read(siteRuleHooksProvider) == null
                ? null
                : SnackBarAction(
                    label: 'Fix this page',
                    onPressed: () => _startPicker(tab),
                  ),
          ),
        );
      return;
    }
    if (_readerCanShow(offer)) {
      unawaited(_pushReader(tab));
    } else {
      unawaited(showChapterSheet(context, offer));
    }
  }

  /// The reader shows image chapters; text chapters get the sheet for now.
  static bool _readerCanShow(ReaderOffer offer) =>
      offer.kind == PageKind.chapterImages && offer.pageCount > 0;

  /// "Fix this page" / "Report an issue" (UI_UX.md, Element picker).
  void _startPicker(BrowserTab tab) {
    if (tab.isStartPage || ref.read(siteRuleHooksProvider) == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _picker = (tabId: tab.id, url: tab.url);
      _barVisible = true;
    });
  }

  void _showEngineDetails(BrowserTab tab) {
    final offer = manualReaderOfferFor(ref.read(engineResultsProvider)[tab.id]);
    if (offer == null) return;
    unawaited(
      showChapterSheet(
        context,
        offer,
        onOpenReader: _readerCanShow(offer) ? () => _pushReader(tab) : null,
        onFixPage: ref.read(siteRuleHooksProvider) == null
            ? null
            : () => _startPicker(tab),
      ),
    );
  }

  Future<void> _pushReader(BrowserTab tab) async {
    if (_readerOpen || !mounted) return;
    _readerOpen = true;
    await context.push<void>(
      AppRoutes.reader,
      extra: ReaderRequest(
        tabId: tab.id,
        isPrivate: tab.isPrivate,
        userAgent: tab.desktopMode ? desktopUserAgent : null,
      ),
    );
    _readerOpen = false;
    if (!mounted) return;
    // The reader may have moved the tab to another chapter; don't reopen it
    // on its own for the page the user just closed it on.
    _autoOpenedUrl = ref.read(engineResultsProvider)[tab.id]?.analysis?.url;
    setState(() => _barVisible = true);
  }

  /// Opens the reader on its own when auto reader mode is on and the engine
  /// is sure, once per page; or for a "Recently read" chapter once its pages
  /// arrive.
  void _maybeOpenReaderFor(
    BrowserTab tab,
    TabEngineState? engineState, {
    required bool autoReader,
  }) {
    if (_readerOpen) return;
    final manual = manualReaderOfferFor(engineState);
    if (manual == null || !_readerCanShow(manual)) return;
    final url = manual.analysis.url;
    final waitingFor = _readerWhenReadyUrl;
    final fromRecent = waitingFor != null && url == waitingFor;
    final confident = readerOfferFor(engineState)?.isConfident ?? false;
    final auto =
        autoReader &&
        confident &&
        url != _autoOpenedUrl &&
        url != _dismissedOfferUrl;
    if (!fromRecent && !auto) return;
    _readerWhenReadyUrl = null;
    _autoOpenedUrl = url;
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushReader(tab));
  }

  // ---- Library ----

  /// Series details when the page is a title page the engine is sure of.
  static TitleInfo? _titlePageInfo(TabEngineState? state) {
    final analysis = state?.analysis;
    if (analysis == null ||
        analysis.kind != PageKind.titleDetails ||
        analysis.kindConfidence < readerConfidenceThreshold) {
      return null;
    }
    return analysis.title;
  }

  /// Opens a library link in this tab; chapters open in the reader once
  /// their pages are found.
  void _openLibraryUrl(String url, {bool openReader = false}) {
    final tab = ref.read(tabsControllerProvider).activeTab;
    if (tab == null) return;
    _load(tab, url);
    if (openReader) _readerWhenReadyUrl = url;
  }

  /// Adds the series of this page (a title page or a chapter) to Reading.
  Future<void> _addToLibrary(BrowserTab tab) async {
    final state = ref.read(engineResultsProvider)[tab.id];
    final library = ref.read(libraryRepositoryProvider);
    final host = displayHost(tab.url);
    final title = _titlePageInfo(state);
    String? name;
    final hooks = ref.read(libraryHooksProvider);
    if (title != null && hooks != null) {
      final pageUrl = state!.analysis!.url;
      final saved = await hooks.addTitle(context, (
        name: title.name,
        host: host,
        titleUrl: pageUrl,
        coverUrl: title.coverUrl,
        coverReferer: pageUrl,
        chapters: _chapterInputs(title),
        tags: title.tags,
      ));
      if (saved != null) _loadFullChapterList(tab, pageUrl, title);
      return;
    }
    if (title != null) {
      name = title.name;
      final id = await library.add(
        name: title.name,
        host: host,
        titleUrl: state!.analysis!.url,
        coverUrl: title.coverUrl,
        coverReferer: state.analysis!.url,
      );
      await library.replaceChapters(
        id,
        _chapterInputs(title),
        keepMissing: title.listPages.isNotEmpty || title.pager != null,
      );
      _loadFullChapterList(tab, state.analysis!.url, title);
    } else {
      final extraction = state?.analysis?.extraction;
      name = extraction?.titleName;
      if (name == null || name.isEmpty) return;
      await library.add(
        name: name,
        host: host,
        titleUrl: extraction?.chapterList?.url,
      );
    }
    _showSnack('Added $name to Reading');
  }

  Future<void> _showLibraryTitle(BrowserTab tab) async {
    final state = ref.read(engineResultsProvider)[tab.id];
    final name =
        _titlePageInfo(state)?.name ?? state?.analysis?.extraction?.titleName;
    final hooks = ref.read(libraryHooksProvider);
    if (name == null || hooks == null) return;
    final entry = await ref
        .read(libraryRepositoryProvider)
        .watchTitle(displayHost(tab.url), name)
        .first;
    if (entry == null || !mounted) return;
    await hooks.showTitle(context, entry.id, _openLibraryUrl);
  }

  static List<LibraryChapterInput> _chapterInputs(TitleInfo title) => [
    for (final chapter in title.chapters)
      (url: chapter.url, label: chapter.label, number: chapter.number),
  ];

  /// Keeps library titles' covers and chapter lists fresh when their series
  /// page is opened in a normal tab.
  void _onEngineResults(
    Map<String, TabEngineState>? previous,
    Map<String, TabEngineState> next,
  ) {
    final tabs = ref.read(tabsControllerProvider).tabs;
    for (final entry in next.entries) {
      _recordOpenedChapter(
        tabs,
        entry.key,
        previous?[entry.key]?.analysis,
        entry.value.analysis,
      );
      final title = _titlePageInfo(entry.value);
      if (title == null) continue;
      if (identical(_titlePageInfo(previous?[entry.key]), title)) continue;
      final tab = tabs.where((tab) => tab.id == entry.key).firstOrNull;
      if (tab == null || tab.isPrivate) continue;
      final url = entry.value.analysis!.url;
      unawaited(
        ref
            .read(libraryRepositoryProvider)
            .updateFromTitlePage(
              host: displayHost(url),
              name: title.name,
              pageUrl: url,
              chapters: _chapterInputs(title),
              coverUrl: title.coverUrl,
              keepMissing: title.listPages.isNotEmpty || title.pager != null,
            ),
      );
      _loadFullChapterList(tab, url, title);
    }
  }

  /// A chapter of a named series opened in a normal tab counts for
  /// "Recently read" even if the reader never opens (D22). Plain pages,
  /// home pages and listings stay in History only.
  void _recordOpenedChapter(
    List<BrowserTab> tabs,
    String tabId,
    PageAnalysis? previous,
    PageAnalysis? analysis,
  ) {
    final extraction = analysis?.extraction;
    if (analysis == null ||
        extraction == null ||
        analysis.kind != PageKind.chapterImages ||
        analysis.kindConfidence < readerConfidentThreshold) {
      return;
    }
    final name = extraction.titleName?.trim() ?? '';
    if (name.isEmpty || extraction.pages.isEmpty) return;
    // Once per page load, not on every lazy-image update.
    if (previous != null &&
        previous.url == analysis.url &&
        previous.extraction?.titleName == extraction.titleName) {
      return;
    }
    final tab = tabs.where((tab) => tab.id == tabId).firstOrNull;
    if (tab == null || tab.isPrivate) return;
    unawaited(
      ref
          .read(readingProgressRepositoryProvider)
          .recordOpened(
            chapterUrl: extraction.parts?.urls.first ?? analysis.url,
            host: displayHost(analysis.url),
            pageCount: extraction.pages.length,
            titleName: name,
            chapterLabel: extraction.chapterLabel ?? '',
          ),
    );
  }

  /// Series whose other chapter-list pages are being read off screen.
  final Set<String> _listLoads = {};

  /// When each series' whole list was last gathered. Pressing the page's
  /// own list buttons re-analyses it, so this keeps that from starting a
  /// new off-screen load every time.
  final Map<String, DateTime> _listLoadedAt = {};
  static const Duration _listReloadAfter = Duration(minutes: 10);

  /// When a series' chapter list has more pages, reads them all off screen
  /// and stores the whole list, for titles in the library only.
  void _loadFullChapterList(BrowserTab tab, String pageUrl, TitleInfo title) {
    if ((title.listPages.isEmpty && title.pager == null) || tab.isPrivate) {
      return;
    }
    final host = displayHost(pageUrl);
    final key = '$host\u0000${title.name}';
    final loadedAt = _listLoadedAt[key];
    if (loadedAt != null &&
        DateTime.now().difference(loadedAt) < _listReloadAfter) {
      return;
    }
    if (!_listLoads.add(key)) return;
    final library = ref.read(libraryRepositoryProvider);
    final analyzer = ref.read(pageAnalyzerProvider);
    unawaited(() async {
      try {
        final entry = await library.watchTitle(host, title.name).first;
        if (entry == null) return;
        final full = await fullChapterList(
          title,
          analyzer,
          pageUrl: pageUrl,
          userAgent: tab.desktopMode ? desktopUserAgent : null,
        );
        await library.updateFromTitlePage(
          host: host,
          name: title.name,
          pageUrl: pageUrl,
          chapters: full.chapters,
          keepMissing: !full.complete,
        );
        if (full.complete) _listLoadedAt[key] = DateTime.now();
      } finally {
        _listLoads.remove(key);
      }
    }());
  }

  /// "Read first" on a series whose page lists only its newest chapters:
  /// reads the whole list off screen, then opens the oldest chapter.
  Future<void> _readFirst(BrowserTab tab, TitleInfo title) async {
    final pageUrl = tab.url;
    _showSnack('Finding the first chapter…');
    final full = await fullChapterList(
      title,
      ref.read(pageAnalyzerProvider),
      pageUrl: pageUrl,
      userAgent: tab.desktopMode ? desktopUserAgent : null,
    );
    if (!mounted) return;
    final chapters = full.chapters;
    if (chapters.isEmpty) {
      _showSnack('Could not find the first chapter');
      return;
    }
    if (!full.complete) _showSnack('Some list pages did not load');
    // Keep the whole list for a series in the library.
    if (!tab.isPrivate) {
      final library = ref.read(libraryRepositoryProvider);
      final host = displayHost(pageUrl);
      if (await library.watchTitle(host, title.name).first != null) {
        await library.updateFromTitlePage(
          host: host,
          name: title.name,
          pageUrl: pageUrl,
          chapters: chapters,
          keepMissing: !full.complete,
        );
      }
    }
    if (!mounted) return;
    _openLibraryUrl(chapters.last.url, openReader: true);
  }

  Future<void> _setRecentReadLimit() async {
    final current = ref.read(recentReadLimitProvider).value ?? 10;
    final chosen = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Recently read limit'),
        children: [
          RadioGroup<int>(
            groupValue: current,
            onChanged: (value) => Navigator.pop(context, value),
            child: Column(
              children: [
                for (final limit in BrowserSettingsRepository.recentReadLimits)
                  RadioListTile<int>(
                    value: limit,
                    title: Text('$limit chapters'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (chosen != null) {
      await ref
          .read(browserSettingsRepositoryProvider)
          .setRecentReadLimit(chosen);
    }
  }

  Future<void> _clearRecentlyRead() async {
    final repository = ref.read(readingProgressRepositoryProvider);
    final cleared = await repository.clear();
    if (!mounted || cleared.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        content: const Text('Recently read cleared'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(repository.restore(cleared)),
        ),
      ),
    );
  }

  Future<void> _openExternally(String url) async {
    final uri = Uri.tryParse(url);
    final opened =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) _showSnack('No other browser could open this page');
  }

  Future<void> _clearHistory() async {
    final cleared = await ref.read(historyRepositoryProvider).clear();
    if (!mounted || cleared.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        content: const Text('Browsing history cleared'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () =>
              unawaited(ref.read(historyRepositoryProvider).restore(cleared)),
        ),
      ),
    );
  }

  Future<void> _clearSiteData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.cleaning_services_outlined),
        title: const Text('Clear cache and site data?'),
        content: const Text(
          'Sites will forget your logins and preferences. Your history, '
          'bookmarks and shortcuts stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await clearCacheAndSiteData();
    _showSnack('Cache and site data cleared');
  }

  /// Compiles the stored filter lists and fetches missing or old ones,
  /// unless the user turned the ad-blocker off. Only real WebViews use it.
  Future<void> _startAdBlocker() async {
    if (!ref.read(webViewsEnabledProvider)) return;
    final enabled = await ref
        .read(browserSettingsRepositoryProvider)
        .watchAdBlock()
        .first;
    if (!enabled || !mounted) return;
    await ref.read(adBlockerProvider.notifier).start();
  }

  /// Asks what to do about a blocked new window or redirect. Pairs the
  /// user chose "Always block" for are blocked without asking again. The
  /// prompt goes away on its own after a few seconds (D26).
  void _onNavigationBlocked(BrowserTab tab, BlockedNavigation navigation) {
    if (!mounted || navigation.reason == NavigationBlockReason.userRule) {
      return;
    }
    final host = displayHost(navigation.to.toString());
    unawaited(() async {
      final choice = await showBlockedPrompt(
        context,
        message: navigation.isPopup
            ? 'Blocked a new window to $host'
            : 'Blocked a redirect to $host',
      );
      if (!mounted) return;
      switch (choice) {
        case BlockChoice.alwaysBlock:
          await ref
              .read(adBlockRepositoryProvider)
              .setRedirectRule(
                siteOf(navigation.from.host),
                siteOf(navigation.to.host),
                allow: false,
              );
        case BlockChoice.allowOnce:
          _continueBlocked(tab, navigation);
        case BlockChoice.blockOnce || null:
          break;
      }
    }());
  }

  /// Remembers "allow" for this site pair and continues where the page
  /// wanted to go (from the blocked list).
  Future<void> _allowNavigation(
    BrowserTab tab,
    BlockedNavigation navigation,
  ) async {
    await ref
        .read(adBlockRepositoryProvider)
        .setRedirectRule(
          siteOf(navigation.from.host),
          siteOf(navigation.to.host),
          allow: true,
        );
    if (!mounted) return;
    _continueBlocked(tab, navigation);
  }

  /// Opens a blocked new window as a tab, or follows a blocked redirect.
  void _continueBlocked(BrowserTab tab, BlockedNavigation navigation) {
    final url = navigation.to.toString();
    if (navigation.isPopup) {
      _tabs.openTab(url: url, isPrivate: tab.isPrivate);
    } else {
      // The tab moves to [url] first, so this load is not blocked again.
      _load(tab, url);
    }
  }

  /// Pins the site of [url] (its home page) to the home shortcuts. Only
  /// ever on the user's request: nothing is added by browsing (D26).
  Future<void> _addShortcut(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return;
    if (uri.scheme != 'https' && uri.scheme != 'http') return;
    final root = '${uri.scheme}://${uri.host}/';
    final host = displayHost(root);
    final repository = ref.read(shortcutRepositoryProvider);
    final existing = await repository.watchAll().first;
    if (existing.any((shortcut) => displayHost(shortcut.url) == host)) {
      _showSnack('$host is already on your shortcuts');
      return;
    }
    await repository.add(url: root, title: siteNameFromHost(uri.host));
    _showSnack('Added $host to shortcuts');
  }

  /// Shares a copy of this page as an HTML file, to become an engine test
  /// case (D27). Only on the user's request; nothing is uploaded.
  Future<void> _savePageForTesting(BrowserTab tab) async {
    final controller = _registry.controllerFor(tab.id);
    if (controller == null) return;
    final capture = await capturePage(
      controller,
      analysis: ref.read(engineResultsProvider)[tab.id]?.analysis,
    );
    if (!mounted) return;
    if (capture == null) {
      _showSnack('Could not copy this page');
      return;
    }
    final name = capture.fileName(DateTime.now());
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(capture.html),
            mimeType: 'text/html',
            name: name,
          ),
        ],
        fileNameOverrides: [name],
        subject: 'NovelForge page: ${displayHost(capture.url)}',
      ),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openHomeMenu() async {
    final action = await showHomeMenu(context);
    if (!mounted) return;
    switch (action) {
      case HomeMenuAction.newPrivateTab:
        _tabs.openTab(isPrivate: true);
      case HomeMenuAction.editShortcuts:
        await showShortcutsEditor(context);
      case null:
        break;
    }
  }

  Future<void> _onLinkLongPress(BrowserTab tab, String url) async {
    final action = await showLinkSheet(context, url);
    switch (action) {
      case LinkAction.openInNewTab:
        _tabs.openTab(url: url, isPrivate: tab.isPrivate, activate: false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              persist: false,
              content: Text('Opened in a new tab'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      case LinkAction.openInPrivateTab:
        _tabs.openTab(url: url, isPrivate: true);
      case LinkAction.addShortcut:
        await _addShortcut(url);
      case LinkAction.copy:
      case null:
        break;
    }
  }

  void _onScrollDelta(int delta) {
    // Hide on scroll down, show on scroll up; ignore jitter.
    if (delta > 12 && _barVisible) setState(() => _barVisible = false);
    if (delta < -12 && !_barVisible) setState(() => _barVisible = true);
  }

  Future<void> _goBack(BrowserTab tab) async {
    await _registry.controllerFor(tab.id)?.goBack();
  }

  Future<void> _goForward(BrowserTab tab) async {
    await _registry.controllerFor(tab.id)?.goForward();
  }

  Future<void> _reloadOrStop(BrowserTab tab) async {
    final controller = _registry.controllerFor(tab.id);
    if (tab.isLoading) {
      await controller?.stopLoading();
      _tabs.onLoadStopped(tab.id);
    } else {
      await controller?.reload();
    }
  }

  void _goHome(BrowserTab tab) {
    unawaited(_registry.controllerFor(tab.id)?.stopLoading());
    _tabs.goHome(tab.id);
    setState(() => _barVisible = true);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(engineResultsProvider, _onEngineResults);
    ref.listen(openUrlRequestsProvider, (_, request) {
      if (request != null) _consumeOpenUrlRequest();
    });
    final state = ref.watch(tabsControllerProvider);
    final tab = state.activeTab;
    final webViewsEnabled = ref.watch(webViewsEnabledProvider);
    final engineState = tab == null || tab.isStartPage
        ? null
        : ref.watch(engineResultsProvider.select((all) => all[tab.id]));
    final autoReader =
        tab != null &&
        !tab.isStartPage &&
        ref.watch(effectiveAutoReaderProvider(displayHost(tab.url)));
    // The chip appears on its own only with auto reader mode on for this
    // site; the toggle in the header works either way.
    final found = autoReader ? readerOfferFor(engineState) : null;
    final offer = found?.analysis.url == _dismissedOfferUrl ? null : found;
    if (tab != null && !tab.isStartPage) {
      _maybeOpenReaderFor(tab, engineState, autoReader: autoReader);
    }
    final titlePage = tab == null || tab.isPrivate
        ? null
        : _titlePageInfo(engineState);
    final readerToggle = manualReaderOfferFor(engineState) == null
        ? ReaderToggle.unavailable
        : ReaderToggle.available;

    if (tab == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final tabCount = tab.isPrivate
        ? state.privateTabs.length
        : state.normalTabs.length;
    final siteRuleHooks = ref.watch(siteRuleHooksProvider);
    final picker = _picker;
    final picking =
        picker != null &&
        siteRuleHooks != null &&
        picker.tabId == tab.id &&
        !tab.isStartPage;
    // The home page has its own search pill and menu at the top.
    final showHeader = !tab.isStartPage;

    final Widget page;
    if (tab.isStartPage) {
      page = StartPage(
        isPrivate: tab.isPrivate,
        tabCount: tabCount,
        onSearchTap: () => _openAddress(tab),
        onSiteTap: (url) => _load(tab, url),
        onReadingTap: (url) => _openLibraryUrl(url, openReader: true),
        onTabsTap: () => _openTabSwitcher(tab),
        onMenuTap: _openHomeMenu,
        onEditShortcuts: () => showShortcutsEditor(context),
      );
    } else if (webViewsEnabled) {
      page = TabWebView(
        key: ValueKey(tab.id),
        tab: tab,
        onLinkLongPress: (url) => _onLinkLongPress(tab, url),
        onScrollDelta: _onScrollDelta,
        onNavigationBlocked: (navigation) =>
            _onNavigationBlocked(tab, navigation),
      );
    } else {
      page = Center(child: Text(tab.url));
    }

    final screen = PopScope(
      canPop: !tab.canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_goBack(tab));
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              if (showHeader)
                ClipRect(
                  child: AnimatedAlign(
                    duration: Motion.of(context, Motion.short),
                    curve: Motion.standard,
                    alignment: Alignment.bottomCenter,
                    heightFactor: _barVisible ? 1 : 0,
                    child: BrowserHeader(
                      tab: tab,
                      reader: readerToggle,
                      onBack: () => _goBack(tab),
                      onForward: () => _goForward(tab),
                      onAddressTap: () => _openAddress(tab),
                      onReaderTap: () => _openReader(tab),
                      onReload: () => _reloadOrStop(tab),
                      onMenuTap: () => _openPageSheet(tab, tabCount: tabCount),
                      onHome: () => _goHome(tab),
                    ),
                  ),
                ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: page),
                    if (picking)
                      Positioned(
                        left: Spacing.sm,
                        right: Spacing.sm,
                        bottom: Spacing.sm,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: siteRuleHooks.pickerBar(
                              tabId: tab.id,
                              pageUrl: picker.url,
                              isPrivate: tab.isPrivate,
                              onClose: () => setState(() => _picker = null),
                            ),
                          ),
                        ),
                      )
                    else
                      Positioned(
                        left: Spacing.lg,
                        right: Spacing.lg,
                        bottom: Spacing.lg,
                        child: Center(
                          child: titlePage != null
                              ? _SeriesBar(
                                  host: displayHost(tab.url),
                                  title: titlePage,
                                  onAdd: () => _addToLibrary(tab),
                                  onOpen: () => _showLibraryTitle(tab),
                                  onRead: (url) =>
                                      _openLibraryUrl(url, openReader: true),
                                  onReadFirst: () => _readFirst(tab, titlePage),
                                )
                              : ReaderChipSlot(
                                  offer: offer,
                                  onTap: (_) => _openReader(tab),
                                  onDismissed: (offer) => setState(
                                    () =>
                                        _dismissedOfferUrl = offer.analysis.url,
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Private tabs get the plum theme end to end (bar, start page, sheets).
    return tab.isPrivate
        ? Theme(data: AppTheme.private(), child: screen)
        : screen;
  }
}

/// On a series page: "Add to library" (or the folder it is in, to open its
/// sheet) next to "Read first" / "Continue" (UI_UX.md, Series bar).
class _SeriesBar extends ConsumerWidget {
  const _SeriesBar({
    required this.host,
    required this.title,
    required this.onAdd,
    required this.onOpen,
    required this.onRead,
    required this.onReadFirst,
  });

  final String host;
  final TitleInfo title;
  final VoidCallback onAdd;
  final VoidCallback onOpen;
  final ValueChanged<String> onRead;

  /// "Read first" when the page lists only the newest chapters.
  final VoidCallback onReadFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entry = ref
        .watch(libraryEntryProvider((host: host, name: title.name)))
        .value;
    final progress =
        ref.watch(hostProgressProvider(host)).value ??
        const <String, ReadingProgressEntry>{};
    // The library keeps the whole list (every list page); the page may
    // show only its newest part.
    final stored = entry == null
        ? const <LibraryChapter>[]
        : ref.watch(libraryChaptersProvider(entry.id)).value ??
              const <LibraryChapter>[];
    final useStored = stored.length > title.chapters.length;
    final action = seriesAction(
      chapters: useStored
          ? [
              for (final chapter in stored)
                TitleChapterLink(
                  url: chapter.url,
                  label: chapter.label,
                  number: chapter.number,
                ),
            ]
          : title.chapters,
      entry: entry,
      progress: progress,
      listComplete:
          useStored ||
          (title.listPages.isEmpty && (title.pager?.count ?? 1) <= 1),
    );
    return Material(
      elevation: 3,
      color: colors.surfaceContainerHigh,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(Radii.pill),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: TextButton.icon(
                onPressed: entry != null ? onOpen : onAdd,
                icon: Icon(
                  entry != null
                      ? Icons.library_add_check_rounded
                      : Icons.library_add_outlined,
                ),
                label: Text(
                  entry != null
                      ? LibraryStatus.fromWire(entry.status).label
                      : 'Add to library',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: Spacing.xs),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: FilledButton(
                    onPressed: action.findFirst
                        ? onReadFirst
                        : () => onRead(action.url),
                    child: Text(
                      action.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
