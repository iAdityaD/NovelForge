import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/ad_block_repository.dart';
import '../../../data/repositories/browser_settings_repository.dart';
import '../../../data/repositories/site_icon_repository.dart';
import '../../../engine_host/adblock/ad_blocker.dart';
import '../../../engine_host/adblock/blocked_log.dart';
import '../../../engine_host/adblock/cosmetic_script.dart';
import '../../../engine_host/adblock/navigation_guard.dart';
import '../../../engine_host/adblock/resource_type.dart';
import '../../../engine_host/bridge/engine_models.dart';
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
    required this.onNavigationBlocked,
    super.key,
  });

  final BrowserTab tab;
  final void Function(String url) onLinkLongPress;

  /// A redirect or new window to another site was stopped.
  final void Function(BlockedNavigation navigation) onNavigationBlocked;

  /// Vertical scroll change, used to hide and show the bottom bar.
  final void Function(int delta) onScrollDelta;

  @override
  ConsumerState<TabWebView> createState() => _TabWebViewState();
}

class _TabWebViewState extends ConsumerState<TabWebView> {
  PullToRefreshController? _pullToRefresh;
  int _lastScrollY = 0;
  final _cosmetic = CosmeticScript();

  /// Hosts the engine found this page's chapter images on; the ad-blocker
  /// never blocks them.
  Set<String> _chapterHosts = const {};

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

  bool get _adBlockGlobal => ref.read(adBlockProvider).value ?? true;

  /// Whether the ad-blocker applies to a page at [page].
  bool _adBlockOn(Uri page) {
    if (!_adBlockGlobal) return false;
    final off = ref.read(adBlockOffHostsProvider).value ?? const <String>{};
    return !off.contains(displayHost(page.toString()));
  }

  InAppWebViewSettings _settingsFor(BrowserTab tab) => InAppWebViewSettings(
    javaScriptEnabled: true,
    useShouldOverrideUrlLoading: true,
    // Requests go through the ad-blocker only while it is on.
    useShouldInterceptRequest: _adBlockGlobal,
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

  Future<void> _applyInterception() async {
    final controller = ref.read(webViewRegistryProvider).controllerFor(_id);
    if (controller == null) return;
    await controller.setSettings(
      settings: InAppWebViewSettings(useShouldInterceptRequest: _adBlockGlobal),
    );
  }

  /// Puts the hiding CSS for [url] into the page.
  Future<void> _applyCosmetic(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    final page = url == null ? null : Uri.tryParse(url.toString());
    if (page == null || !const {'http', 'https'}.contains(page.scheme)) {
      return;
    }
    final css = _adBlockOn(page)
        ? ref.read(adBlockerProvider.notifier).cosmeticCss(page.host)
        : '';
    if (css.isEmpty) return;
    try {
      await controller.evaluateJavascript(source: _cosmetic.apply(css));
    } on Object {
      // The page is navigating away; the next load applies it again.
    }
  }

  WebResourceResponse? _interceptRequest(WebResourceRequest request) {
    if (request.isForMainFrame ?? false) return null;
    final page = Uri.tryParse(widget.tab.url);
    if (page == null || !_adBlockOn(page)) return null;
    final url = Uri.tryParse(request.url.toString());
    if (url == null) return null;
    final headers = request.headers ?? const <String, String>{};
    final accept = headers['Accept'] ?? headers['accept'];
    final match = ref
        .read(adBlockerProvider.notifier)
        .matchRequest(
          url: url,
          page: page,
          accept: accept,
          chapterImageHosts: _chapterHosts,
        );
    if (match == null) return null;
    final types = requestTypes(url: url, accept: accept);
    ref
        .read(blockedLogProvider.notifier)
        .addRequest(
          _id,
          BlockedRequest(
            url: url,
            type: types.length == 1 ? types.first : ResourceType.other,
            rule: match.rule,
          ),
        );
    return WebResourceResponse(
      contentType: 'text/plain',
      contentEncoding: 'utf-8',
      data: Uint8List(0),
      statusCode: 403,
      reasonPhrase: 'Blocked',
    );
  }

  /// Stops a page from taking the user to another site on its own.
  /// Returns true when the navigation was blocked (and reported).
  bool _blockNavigation(
    Uri? to, {
    required bool isPopup,
    bool? hasGesture,
    bool? isServerRedirect,
  }) {
    final from = Uri.tryParse(widget.tab.url);
    if (from == null || to == null) return false;
    final rules = ref.read(redirectRulesProvider).value ?? const [];
    final reason = decideNavigation(
      (
        from: from,
        to: to,
        isPopup: isPopup,
        hasGesture: hasGesture ?? true,
        isServerRedirect: isServerRedirect ?? false,
      ),
      filters: ref.read(adBlockerProvider).filters,
      adBlockOn: _adBlockOn(from),
      blockRedirects: ref.read(blockRedirectsProvider).value ?? true,
      userRules: {
        for (final rule in rules) (rule.fromHost, rule.toHost): rule.allow,
      },
    );
    if (reason == null) return false;
    final navigation = BlockedNavigation(
      from: from,
      to: to,
      reason: reason,
      isPopup: isPopup,
    );
    ref.read(blockedLogProvider.notifier).addNavigation(_id, navigation);
    widget.onNavigationBlocked(navigation);
    return true;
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

    // Keep the ad-blocker inputs loaded; requests read them synchronously.
    ref
      ..listen(adBlockProvider, (previous, next) {
        if (previous?.value != next.value) unawaited(_applyInterception());
      })
      ..listen(adBlockOffHostsProvider, (_, _) {})
      ..listen(blockRedirectsProvider, (_, _) {})
      ..listen(redirectRulesProvider, (_, _) {})
      ..listen(
        engineResultsProvider.select(
          (results) => results[_id]?.analysis?.extraction?.pages,
        ),
        (_, pages) => _chapterHosts = {
          for (final page in pages ?? const <ChapterPage>[])
            ?Uri.tryParse(page.url)?.host.toLowerCase(),
        },
      );

    return InAppWebView(
      keepAlive: registry.keepAliveFor(_id),
      initialUrlRequest: URLRequest(url: WebUri(tab.url)),
      initialSettings: _settingsFor(tab),
      initialUserScripts: engines.engineFor(_id).userScripts(bundle.value),
      pullToRefreshController: _pullToRefresh,
      onWebViewCreated: (controller) {
        registry.attach(_id, controller);
        engines.attach(_id, controller, isPrivate: widget.tab.isPrivate);
      },
      onLoadStart: (controller, url) {
        if (url == null) return;
        _tabs.onLoadStarted(_id, url.toString());
        ref
            .read(engineResultsProvider.notifier)
            .onNavigationStarted(_id, url.toString());
        ref
            .read(blockedLogProvider.notifier)
            .onPageStarted(_id, url.toString());
        unawaited(_applyCosmetic(controller, url));
      },
      shouldInterceptRequest: (controller, request) async =>
          _interceptRequest(request),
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
        unawaited(_applyCosmetic(controller, url));
        await _reportVisit(controller, url);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame ?? true) {
          unawaited(_pullToRefresh?.endRefreshing());
          _tabs.onLoadStopped(_id);
        }
      },
      // Links that want a new window (target=_blank, window.open) open as a
      // new tab of the same kind instead of a popup, unless they lead to
      // another site the user has not allowed.
      onCreateWindow: (controller, action) async {
        final url = action.request.url?.toString();
        final target = url == null ? null : Uri.tryParse(url);
        if (_blockNavigation(
          target,
          isPopup: true,
          hasGesture: action.hasGesture,
        )) {
          return false;
        }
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
        if (!allowed.contains(scheme)) return NavigationActionPolicy.CANCEL;
        final target = action.request.url;
        if (action.isForMainFrame &&
            _blockNavigation(
              target == null ? null : Uri.tryParse(target.toString()),
              isPopup: false,
              hasGesture: action.hasGesture,
              isServerRedirect: action.isRedirect,
            )) {
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
    );
  }
}
