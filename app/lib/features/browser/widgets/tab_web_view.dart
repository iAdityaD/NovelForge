import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/site_icon_repository.dart';
import '../../../engine_host/engine_results.dart';
import '../../../engine_host/engine_script.dart';
import '../../../engine_host/tab_engines.dart';
import '../state/browser_tab.dart';
import '../state/desktop_mode.dart';
import '../state/tabs_controller.dart';
import '../state/web_view_registry.dart';

/// The WebView for one tab. Reports page events to [TabsController].
class TabWebView extends ConsumerStatefulWidget {
  const TabWebView({
    required this.tab,
    required this.onLinkLongPress,
    required this.onScrollDelta,
    super.key,
  });

  final BrowserTab tab;
  final void Function(String url) onLinkLongPress;

  /// Vertical scroll change, used to hide and show the bottom bar.
  final void Function(int delta) onScrollDelta;

  @override
  ConsumerState<TabWebView> createState() => _TabWebViewState();
}

class _TabWebViewState extends ConsumerState<TabWebView> {
  PullToRefreshController? _pullToRefresh;
  int _lastScrollY = 0;

  TabsController get _tabs => ref.read(tabsControllerProvider.notifier);
  String get _id => widget.tab.id;

  @override
  void initState() {
    super.initState();
    _pullToRefresh = PullToRefreshController(
      onRefresh: () async {
        final controller = ref.read(webViewRegistryProvider).controllerFor(_id);
        await controller?.reload();
      },
    );
  }

  InAppWebViewSettings _settingsFor(BrowserTab tab) => InAppWebViewSettings(
    javaScriptEnabled: true,
    useShouldOverrideUrlLoading: true,
    useOnLoadResource: false,
    supportMultipleWindows: true,
    javaScriptCanOpenWindowsAutomatically: false,
    mediaPlaybackRequiresUserGesture: true,
    useWideViewPort: true,
    loadWithOverviewMode: tab.desktopMode,
    builtInZoomControls: true,
    displayZoomControls: false,
    preferredContentMode: tab.desktopMode
        ? UserPreferredContentMode.DESKTOP
        : UserPreferredContentMode.MOBILE,
    userAgent: tab.desktopMode ? desktopUserAgent : null,
    // Private tabs never write to the HTTP cache. Cookies are shared
    // with normal tabs on Android (DECISIONS.md D8).
    cacheEnabled: !tab.isPrivate,
    allowFileAccess: false,
    allowContentAccess: false,
  );

  @override
  void didUpdateWidget(TabWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab.desktopMode != widget.tab.desktopMode) {
      unawaited(_applyDesktopMode(widget.tab));
    }
  }

  Future<void> _applyDesktopMode(BrowserTab tab) async {
    final controller = ref.read(webViewRegistryProvider).controllerFor(_id);
    if (controller == null) return;
    final userAgent = tab.desktopMode
        ? desktopUserAgent
        : await InAppWebViewController.getDefaultUserAgent();
    await controller.setSettings(
      settings: _settingsFor(tab).copy()..userAgent = userAgent,
    );
    await controller.reload();
  }

  Future<void> _reportVisit(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    if (url == null) return;
    final results = await Future.wait([
      controller.getTitle(),
      controller.canGoBack(),
      controller.canGoForward(),
    ]);
    if (!mounted) return;
    _tabs.onVisited(
      _id,
      url: url.toString(),
      title: (results[0] as String?) ?? '',
      canGoBack: results[1] as bool? ?? false,
      canGoForward: results[2] as bool? ?? false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(webViewRegistryProvider);
    final engines = ref.watch(tabEnginesProvider);
    final bundle = ref.watch(engineBundleProvider);
    final tab = widget.tab;

    // The engine must be in the very first page load, so wait for the
    // bundle (a quick asset read) before creating the WebView.
    if (bundle.isLoading) return const SizedBox.expand();

    return InAppWebView(
      keepAlive: registry.keepAliveFor(_id),
      initialUrlRequest: URLRequest(url: WebUri(tab.url)),
      initialSettings: _settingsFor(tab),
      initialUserScripts: engines.engineFor(_id).userScripts(bundle.value),
      pullToRefreshController: _pullToRefresh,
      onWebViewCreated: (controller) {
        registry.attach(_id, controller);
        engines.attach(_id, controller);
      },
      onLoadStart: (controller, url) {
        if (url == null) return;
        _tabs.onLoadStarted(_id, url.toString());
        ref
            .read(engineResultsProvider.notifier)
            .onNavigationStarted(_id, url.toString());
      },
      onProgressChanged: (controller, progress) {
        _tabs.onProgress(_id, progress / 100);
        if (progress >= 100) unawaited(_pullToRefresh?.endRefreshing());
      },
      // The WebView already loaded this icon for the page; keep a copy for
      // shortcuts. Private tabs leave nothing behind.
      onFaviconChanged: (controller, request) async {
        final icon = request.icon;
        if (tab.isPrivate || icon == null) return;
        final url = await controller.getUrl();
        final host = url?.host ?? '';
        if (host.isEmpty) return;
        await ref
            .read(siteIconRepositoryProvider)
            .save(host.startsWith('www.') ? host.substring(4) : host, icon);
      },
      onTitleChanged: (controller, title) =>
          _tabs.onTitleChanged(_id, title ?? ''),
      onUpdateVisitedHistory: (controller, url, isReload) =>
          unawaited(_reportVisit(controller, url)),
      onLoadStop: (controller, url) async {
        unawaited(_pullToRefresh?.endRefreshing());
        _tabs.onLoadStopped(_id);
        await _reportVisit(controller, url);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame ?? true) {
          unawaited(_pullToRefresh?.endRefreshing());
          _tabs.onLoadStopped(_id);
        }
      },
      // Links that want a new window (target=_blank, window.open) open as a
      // new tab of the same kind instead of a popup.
      onCreateWindow: (controller, action) async {
        final url = action.request.url?.toString();
        if (url != null && url.isNotEmpty) {
          ref
              .read(tabsControllerProvider.notifier)
              .openTab(url: url, isPrivate: tab.isPrivate);
        }
        return false;
      },
      onLongPressHitTestResult: (controller, result) {
        final extra = result.extra;
        final isLink =
            result.type == InAppWebViewHitTestResultType.SRC_ANCHOR_TYPE ||
            result.type == InAppWebViewHitTestResultType.SRC_IMAGE_ANCHOR_TYPE;
        if (isLink && extra != null && extra.isNotEmpty) {
          widget.onLinkLongPress(extra);
        }
      },
      onScrollChanged: (controller, x, y) {
        widget.onScrollDelta(y - _lastScrollY);
        _lastScrollY = y;
      },
      // Only web pages load inside tabs; other schemes (intent:, mailto:,
      // market:) are blocked rather than handed to other apps silently.
      shouldOverrideUrlLoading: (controller, action) async {
        final scheme = action.request.url?.scheme ?? '';
        const allowed = {
          'http',
          'https',
          'about',
          'data',
          'blob',
          'javascript',
        };
        return allowed.contains(scheme)
            ? NavigationActionPolicy.ALLOW
            : NavigationActionPolicy.CANCEL;
      },
    );
  }
}
