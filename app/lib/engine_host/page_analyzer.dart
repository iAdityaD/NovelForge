import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'bridge/engine_message.dart';
import 'bridge/engine_models.dart';
import 'engine_script.dart';
import 'tab_engine.dart';

part 'page_analyzer.g.dart';

/// Loads a page of the site the user is reading, off screen, and returns
/// what the engine finds there. Used for the other parts of a chapter that
/// is split over several pages, and for the other pages of a series'
/// chapter list. Only ever called for URLs the engine reported on the
/// user's own page, on the same site (validated in the bridge).
abstract interface class PageAnalyzer {
  Future<PageAnalysis?> analyze(Uri url, {String? userAgent});
}

/// The real thing: a headless WebView with the engine injected. It shares
/// the WebView cookie store, like any other tab.
class HeadlessPageAnalyzer implements PageAnalyzer {
  HeadlessPageAnalyzer(this._bundle);

  final Future<String?> Function() _bundle;

  /// How long one page may take before its last result is used.
  static const Duration timeout = Duration(seconds: 20);

  /// How long to wait for lazy images after the first result.
  static const Duration settle = Duration(milliseconds: 1500);

  @override
  Future<PageAnalysis?> analyze(Uri url, {String? userAgent}) async {
    final bundle = await _bundle();
    if (bundle == null) return null;
    final done = Completer<PageAnalysis?>();
    PageAnalysis? latest;
    Timer? settleTimer;
    void finish() {
      settleTimer?.cancel();
      if (!done.isCompleted) done.complete(latest);
    }

    final engine = TabEngine(
      onMessage: (message) {
        final analysis = switch (message) {
          PageAnalyzed(:final analysis) => analysis,
          ExtractionUpdated(:final extraction) => latest?.copyWith(
            extraction: extraction,
          ),
          _ => null,
        };
        if (analysis == null) return;
        latest = analysis;
        final pending = analysis.extraction?.pendingCount ?? 0;
        settleTimer?.cancel();
        settleTimer = Timer(pending == 0 ? settle : settle * 2, finish);
      },
    );
    final webView = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri.uri(url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        mediaPlaybackRequiresUserGesture: true,
        allowFileAccess: false,
        allowContentAccess: false,
        userAgent: userAgent,
      ),
      initialUserScripts: engine.userScripts(bundle),
      onWebViewCreated: engine.attach,
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame ?? false) finish();
      },
    );
    final timer = Timer(timeout, finish);
    try {
      await webView.run();
      return await done.future;
    } on Object {
      return latest;
    } finally {
      timer.cancel();
      settleTimer?.cancel();
      await webView.dispose();
    }
  }
}

@Riverpod(keepAlive: true)
PageAnalyzer pageAnalyzer(Ref ref) =>
    HeadlessPageAnalyzer(() => ref.read(engineBundleProvider.future));
