import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'bridge/engine_message.dart';
import 'bridge/engine_models.dart';
import 'bridge/protocol.dart';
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

  /// Loads a series page whose chapter list is split over numbered buttons
  /// ([TitleInfo.pager], v6), has the engine press each one, and returns
  /// every chapter it saw. Null when the page shows no such buttons or
  /// gives nothing in time.
  Future<CollectedChapters?> collectChapters(Uri url, {String? userAgent});
}

/// Chapters gathered by [PageAnalyzer.collectChapters], newest first.
typedef CollectedChapters = ({List<TitleChapterLink> chapters, bool complete});

/// The real thing: a headless WebView with the engine injected. It shares
/// the WebView cookie store, like any other tab.
class HeadlessPageAnalyzer implements PageAnalyzer {
  HeadlessPageAnalyzer(this._bundle);

  final Future<String?> Function() _bundle;

  /// How long one page may take before its last result is used.
  static const Duration timeout = Duration(seconds: 20);

  /// How long to wait for lazy images after the first result.
  static const Duration settle = Duration(milliseconds: 1500);

  /// Upper bound for pressing through a chapter list's pages (the engine
  /// waits up to 6 s for each and stops after 100).
  static const Duration collectTimeout = Duration(seconds: 90);

  @override
  Future<CollectedChapters?> collectChapters(
    Uri url, {
    String? userAgent,
  }) async {
    final bundle = await _bundle();
    if (bundle == null) return null;
    final done = Completer<CollectedChapters?>();
    InAppWebViewController? controller;
    var asked = false;
    Timer? quietTimer;
    void finish([CollectedChapters? result]) {
      quietTimer?.cancel();
      if (!done.isCompleted) done.complete(result);
    }

    late final TabEngine engine;
    engine = TabEngine(
      onMessage: (message) {
        switch (message) {
          case PageAnalyzed(:final analysis) when !asked:
            final pager = analysis.title?.pager;
            quietTimer?.cancel();
            if (pager == null) {
              // The list may still be rendering: give it a moment.
              quietTimer = Timer(settle * 2, finish);
              return;
            }
            final webView = controller;
            if (webView == null) return;
            asked = true;
            unawaited(engine.send(webView, EngineCommand.collectChapters));
          case ChapterList(:final chapters, :final complete) when asked:
            finish((chapters: chapters, complete: complete));
          case EngineError(:final stage) when stage == 'collectChapters':
            finish();
          default:
            break;
        }
      },
    );
    final webView = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri.uri(url)),
      initialSettings: _settings(userAgent),
      initialUserScripts: engine.userScripts(bundle),
      onWebViewCreated: (created) {
        controller = created;
        engine.attach(created);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame ?? false) finish();
      },
    );
    final firstTimer = Timer(timeout, () {
      if (!asked) finish();
    });
    final timer = Timer(collectTimeout, finish);
    try {
      await webView.run();
      return await done.future;
    } on Object {
      return null;
    } finally {
      firstTimer.cancel();
      timer.cancel();
      quietTimer?.cancel();
      await webView.dispose();
    }
  }

  static InAppWebViewSettings _settings(String? userAgent) =>
      InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        mediaPlaybackRequiresUserGesture: true,
        allowFileAccess: false,
        allowContentAccess: false,
        userAgent: userAgent,
      );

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
      initialSettings: _settings(userAgent),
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
