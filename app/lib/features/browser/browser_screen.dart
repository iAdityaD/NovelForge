import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/open_url_request.dart';
import '../../core/url/address_input.dart';
import '../../engine_host/engine_results.dart';
import '../../engine_host/reader_offer.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import 'screens/address_screen.dart';
import 'screens/tab_switcher_screen.dart';
import 'state/browser_tab.dart';
import 'state/tabs_controller.dart';
import 'state/web_view_registry.dart';
import 'state/web_views_enabled.dart';
import 'widgets/browser_bar.dart';
import 'widgets/chapter_sheet.dart';
import 'widgets/home_menu_sheet.dart';
import 'widgets/link_sheet.dart';
import 'widgets/page_sheet.dart';
import 'widgets/reader_chip.dart';
import 'widgets/shortcuts_editor.dart';
import 'widgets/start_page.dart';
import 'widgets/tab_web_view.dart';

/// The browser: the active tab's page with the bottom bar (UI_UX.md,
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
    if (controller != null && !tab.isStartPage) {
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

  Future<void> _openPageSheet(BrowserTab tab) async {
    final action = await showPageSheet(
      context,
      tab,
      onDesktopModeChanged: (enabled) =>
          _tabs.setDesktopMode(tab.id, enabled: enabled),
    );
    final controller = _registry.controllerFor(tab.id);
    switch (action) {
      case PageAction.reload:
        await controller?.reload();
      case PageAction.stop:
        await controller?.stopLoading();
        _tabs.onLoadStopped(tab.id);
      case PageAction.forward:
        await controller?.goForward();
      case PageAction.newTab:
        _tabs.openTab();
      case PageAction.newPrivateTab:
        _tabs.openTab(isPrivate: true);
      case PageAction.menu:
        await _openHomeMenu();
      case null:
        break;
    }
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

  @override
  Widget build(BuildContext context) {
    ref.listen(openUrlRequestsProvider, (_, request) {
      if (request != null) _consumeOpenUrlRequest();
    });
    final state = ref.watch(tabsControllerProvider);
    final tab = state.activeTab;
    final webViewsEnabled = ref.watch(webViewsEnabledProvider);
    final found = tab == null || tab.isStartPage
        ? null
        : readerOfferFor(
            ref.watch(engineResultsProvider.select((all) => all[tab.id])),
          );
    final offer = found?.analysis.url == _dismissedOfferUrl ? null : found;

    if (tab == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final tabCount = tab.isPrivate
        ? state.privateTabs.length
        : state.normalTabs.length;
    // The home page has its own search pill and menu at the top.
    final showBar = !tab.isStartPage;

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
          bottom: false,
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
                    onDismissed: (offer) =>
                        setState(() => _dismissedOfferUrl = offer.analysis.url),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: !showBar
            ? null
            : AnimatedSlide(
                duration: Motion.short,
                offset: _barVisible ? Offset.zero : const Offset(0, 1),
                child: AnimatedSize(
                  duration: Motion.short,
                  child: SizedBox(
                    height: _barVisible ? null : 0,
                    child: BrowserBar(
                      tab: tab,
                      tabCount: tabCount,
                      onBack: () => _goBack(tab),
                      onAddressTap: () => _openAddress(tab),
                      onTabsTap: () => _openTabSwitcher(tab),
                      onMenuTap: () => _openPageSheet(tab),
                    ),
                  ),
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
