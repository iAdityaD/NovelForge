import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/library/visit_match.dart';
import '../../core/navigation/library_hooks.dart';
import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/routes.dart';
import '../../core/navigation/site_rule_hooks.dart';
import '../../core/url/address_input.dart';
import '../../core/url/search_engine.dart';
import '../../data/repositories/ad_block_repository.dart';
import '../../data/repositories/browser_settings_repository.dart';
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
import '../../engine_host/full_chapter_list.dart';
import '../../engine_host/page_analyzer.dart';
import '../../engine_host/reader_offer.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import 'screens/address_screen.dart';
import 'screens/tab_switcher_screen.dart';
import 'state/browser_tab.dart';
import 'state/desktop_mode.dart';
import 'state/site_data.dart';
import 'state/tabs_controller.dart';
import 'state/web_view_registry.dart';
import 'state/web_views_enabled.dart';
import 'widgets/blocked_prompt.dart';
import 'widgets/blocked_sheet.dart';
import 'widgets/browser_header.dart';
import 'widgets/home_menu_sheet.dart';
import 'widgets/link_sheet.dart';
import 'widgets/page_sheet.dart';
import 'widgets/shortcuts_editor.dart';
import 'widgets/start_page.dart';
import 'widgets/tab_web_view.dart';
import 'widgets/web_frame/web_frame.dart';
import 'widgets/web_page_notice.dart';

/// The browser: the active tab's page under the browsing header (UI_UX.md,
/// Browser). Only the active tab's WebView widget is built; the others stay
/// alive natively (see WebViewRegistry).
class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  /// The web build's notice over pages, once the user hid it.
  bool _webNoticeClosed = false;

  bool _barVisible = true;

  /// The last page of each tab checked against the library, so a page is
  /// marked read once per visit.
  final Map<String, String> _trackedUrls = {};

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
    final action = await showPageSheet(
      context,
      tab,
      tabCount: tabCount,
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
      case PageAction.addShortcut:
        await _addShortcut(tab.url);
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
      case PageAction.clearSiteData:
        await _clearSiteData();
      case null:
        break;
    }
  }

  /// "Fix this page" / "Report an issue" (UI_UX.md, Element picker).
  void _startPicker(BrowserTab tab) {
    if (tab.isStartPage || ref.read(siteRuleHooksProvider) == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _picker = (tabId: tab.id, url: tab.url);
      _barVisible = true;
    });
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

  /// Opens a library link in this tab.
  void _openLibraryUrl(String url) {
    final tab = ref.read(tabsControllerProvider).activeTab;
    if (tab == null) return;
    _load(tab, url);
  }

  /// The header's library button (D35): opens the comic this page belongs
  /// to, or saves this page as a comic. Nothing is added on its own; the
  /// user names the comic, and the engine's details fill in the rest only
  /// when it is sure this is a series page.
  Future<void> _onLibraryTap(BrowserTab tab) async {
    if (tab.isPrivate || !tab.url.startsWith('http')) return;
    final library = ref.read(libraryRepositoryProvider);
    final owner = await library.watchOwner(tab.url).first;
    if (!mounted) return;
    if (owner != null) {
      final hooks = ref.read(libraryHooksProvider);
      if (hooks != null) {
        await hooks.showTitle(context, owner.id, _openLibraryUrl);
      }
      return;
    }
    final state = ref.read(engineResultsProvider)[tab.id];
    final title = state?.analysis?.url == tab.url
        ? _titlePageInfo(state)
        : null;
    final name = await _askComicName(
      title?.name ?? comicNameFromPageTitle(tab.title),
    );
    if (name == null || !mounted) return;
    final host = displayHost(tab.url);
    final draft = (
      name: name,
      host: host,
      titleUrl: tab.url,
      coverUrl: title?.coverUrl,
      coverReferer: title?.coverUrl == null ? null : tab.url,
      chapters: title == null
          ? const <LibraryChapterInput>[]
          : _chapterInputs(title),
      tags: title?.tags ?? const <String>[],
    );
    final hooks = ref.read(libraryHooksProvider);
    if (hooks != null) {
      final saved = await hooks.addTitle(context, draft);
      if (saved != null && title != null) {
        _loadFullChapterList(tab, tab.url, title);
      }
      return;
    }
    final id = await library.add(
      name: name,
      host: host,
      titleUrl: tab.url,
      coverUrl: draft.coverUrl,
      coverReferer: draft.coverReferer,
    );
    await library.replaceChapters(id, draft.chapters);
    _showSnack('Added $name to your library');
  }

  /// Asks for the comic's name, filled in with a guess.
  Future<String?> _askComicName(String initial) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _ComicNameDialog(initial: initial),
    );
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Marks a page read when it is a chapter of a comic in the library,
  /// once it has loaded. Other pages are not stored (D35).
  void _onTabs(TabsState? previous, TabsState next) {
    for (final tab in next.tabs) {
      if (tab.isPrivate || tab.isStartPage || tab.isLoading) continue;
      if (!tab.url.startsWith('http') || _trackedUrls[tab.id] == tab.url) {
        continue;
      }
      _trackedUrls[tab.id] = tab.url;
      unawaited(
        ref
            .read(libraryRepositoryProvider)
            .recordVisit(url: tab.url, pageTitle: tab.title),
      );
    }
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

  Future<void> _clearSiteData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.cleaning_services_outlined),
        title: const Text('Clear cache and site data?'),
        content: const Text(
          'Sites will forget your logins and preferences. Your library, '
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
    ref.listen(tabsControllerProvider, _onTabs);
    ref.listen(openUrlRequestsProvider, (_, request) {
      if (request != null) _consumeOpenUrlRequest();
    });
    final state = ref.watch(tabsControllerProvider);
    final tab = state.activeTab;
    final webViewsEnabled = ref.watch(webViewsEnabledProvider);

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
        onReadingTap: _openLibraryUrl,
        onTabsTap: () => _openTabSwitcher(tab),
        onMenuTap: _openHomeMenu,
        onEditShortcuts: () => showShortcutsEditor(context),
      );
    } else if (kIsWeb) {
      // The web build shows pages in a frame (D32).
      page = Stack(
        children: [
          Positioned.fill(
            child: WebFrame(
              key: ValueKey(tab.id),
              url: tab.url,
              onLoaded: () => _tabs.onLoadStopped(tab.id),
            ),
          ),
          if (!_webNoticeClosed)
            Positioned(
              left: Spacing.md,
              right: Spacing.md,
              bottom: Spacing.md,
              child: WebPageNotice(
                url: tab.url,
                onClose: () => setState(() => _webNoticeClosed = true),
              ),
            ),
        ],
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
                      inLibrary:
                          !tab.isPrivate &&
                          ref.watch(libraryOwnerProvider(tab.url)).value !=
                              null,
                      onBack: () => _goBack(tab),
                      onForward: () => _goForward(tab),
                      onAddressTap: () => _openAddress(tab),
                      onLibraryTap: () => _onLibraryTap(tab),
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

/// Names a comic before it is added to the library. Owns its text
/// controller, so the field outlives the dialog's closing animation.
class _ComicNameDialog extends StatefulWidget {
  const _ComicNameDialog({required this.initial});

  final String initial;

  @override
  State<_ComicNameDialog> createState() => _ComicNameDialogState();
}

class _ComicNameDialogState extends State<_ComicNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.library_add_outlined),
      title: const Text('Add this comic to your library'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Comic name'),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Next'),
        ),
      ],
    );
  }
}
