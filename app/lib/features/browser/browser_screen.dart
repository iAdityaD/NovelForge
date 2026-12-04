import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/navigation/open_url_request.dart';
import '../../core/url/address_input.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/history_repository.dart';
import '../../engine_host/engine_results.dart';
import '../../engine_host/reader_offer.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import 'screens/address_screen.dart';
import 'screens/tab_switcher_screen.dart';
import 'state/browser_tab.dart';
import 'state/site_data.dart';
import 'state/tabs_controller.dart';
import 'state/web_view_registry.dart';
import 'state/web_views_enabled.dart';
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

  TabsController get _tabs => ref.read(tabsControllerProvider.notifier);
  WebViewRegistry get _registry => ref.read(webViewRegistryProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _tabs.restoreSession();
      _consumeOpenUrlRequest();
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
    if (current != null) _load(current, resolveAddressInput(text));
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
    final action = await showPageSheet(
      context,
      tab,
      tabCount: tabCount,
      readerSummary: manual == null ? null : _readerSummary(manual),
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
      _showSnack('No chapter found on this page yet');
      return;
    }
    unawaited(showChapterSheet(context, offer));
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
              content: Text('Opened in a new tab'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      case LinkAction.openInPrivateTab:
        _tabs.openTab(url: url, isPrivate: true);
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
    final readerToggle = manualReaderOfferFor(engineState) == null
        ? ReaderToggle.unavailable
        : ReaderToggle.available;

    if (tab == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final tabCount = tab.isPrivate
        ? state.privateTabs.length
        : state.normalTabs.length;
    // The home page has its own search pill and menu at the top.
    final showHeader = !tab.isStartPage;

    final Widget page;
    if (tab.isStartPage) {
      page = StartPage(
        isPrivate: tab.isPrivate,
        tabCount: tabCount,
        onSearchTap: () => _openAddress(tab),
        onSiteTap: (url) => _load(tab, url),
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
                    Positioned(
                      left: Spacing.lg,
                      right: Spacing.lg,
                      bottom: Spacing.lg,
                      child: Center(
                        child: ReaderChipSlot(
                          offer: offer,
                          onTap: (offer) => showChapterSheet(context, offer),
                          onDismissed: (offer) => setState(
                            () => _dismissedOfferUrl = offer.analysis.url,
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
