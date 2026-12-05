import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../bridge/engine_models.dart';

/// A copy of a page as the user sees it, for turning into an engine test
/// case ("Save page for testing", D27). Only made when the user asks.
class PageCapture {
  const PageCapture({required this.url, required this.html});

  final String url;

  /// One HTML file: a header comment with the URL, screen size and what
  /// the engine decided, then the page's current DOM.
  final String html;

  /// A file name like `mangafire.to-2026-12-05-1130.html`.
  String fileName(DateTime now) {
    final host = Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? 'page';
    String two(int value) => value.toString().padLeft(2, '0');
    return '$host-${now.year}-${two(now.month)}-${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.html';
  }
}

/// Largest page copy kept (characters of HTML).
const int maxCaptureLength = 8 * 1024 * 1024;

/// Runs in the page. Copies the DOM after scripts have run, without
/// scripts, typed form values or NovelForge's own overlay, and writes each
/// image's real size and current source onto it, so the copy can be
/// analysed offline exactly as it was on screen. Reads no cookies or
/// storage.
const String _captureSource = r'''
(() => {
  const live = Array.from(document.querySelectorAll('img'));
  const copy = document.documentElement.cloneNode(true);
  const copies = Array.from(copy.querySelectorAll('img'));
  live.forEach((image, index) => {
    const target = copies[index];
    if (!target) return;
    const rect = image.getBoundingClientRect();
    if (image.naturalWidth > 0) {
      target.setAttribute('width', String(image.naturalWidth));
      target.setAttribute('height', String(image.naturalHeight));
    }
    target.setAttribute('data-nf-shown', Math.round(rect.width) + 'x' + Math.round(rect.height));
    if (image.currentSrc) target.setAttribute('src', image.currentSrc);
  });
  copy.querySelectorAll('script, [data-nf-overlay]').forEach((node) => node.remove());
  copy.querySelectorAll('input, textarea, select').forEach((field) => {
    field.removeAttribute('value');
    if (field.tagName === 'TEXTAREA') field.textContent = '';
  });
  copy.querySelectorAll('iframe').forEach((frame) => frame.removeAttribute('srcdoc'));
  return JSON.stringify({
    url: location.href,
    title: document.title,
    width: window.innerWidth,
    height: window.innerHeight,
    scrollY: Math.round(window.scrollY),
    scrollHeight: document.documentElement.scrollHeight,
    html: '<!doctype html>\n' + copy.outerHTML,
  });
})()
''';

/// Copies the page shown in [controller]. Null if the page gave nothing
/// usable.
Future<PageCapture?> capturePage(
  InAppWebViewController controller, {
  PageAnalysis? analysis,
}) async {
  final Object? raw;
  try {
    raw = await controller.evaluateJavascript(source: _captureSource);
  } on Object {
    return null;
  }
  if (raw is! String) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final url = decoded['url'];
  final html = decoded['html'];
  if (url is! String || html is! String || html.length > maxCaptureLength) {
    return null;
  }
  final header = const JsonEncoder.withIndent('  ').convert({
    'novelforgeCapture': 1,
    'url': url,
    'title': decoded['title'],
    'viewport': {'width': decoded['width'], 'height': decoded['height']},
    'scrollY': decoded['scrollY'],
    'scrollHeight': decoded['scrollHeight'],
    'engine': analysis == null ? null : describeAnalysis(analysis),
  });
  // "--" can't appear inside an HTML comment.
  final safeHeader = header.replaceAll('--', '- -');
  return PageCapture(url: url, html: '<!-- $safeHeader -->\n$html');
}

/// What the engine decided, in short, for the capture header.
Map<String, Object?> describeAnalysis(PageAnalysis analysis) {
  final extraction = analysis.extraction;
  final title = analysis.title;
  return {
    'kind': analysis.kind.name,
    'confidence': {
      for (final entry in analysis.confidence.entries)
        entry.key.name: double.parse(entry.value.toStringAsFixed(2)),
    },
    'signals': analysis.signals,
    if (extraction != null)
      'extraction': {
        'pages': extraction.pages.length,
        'uncertain': extraction.pages.where((page) => page.uncertain).length,
        'dropped': extraction.dropped.length,
        'chapterLabel': extraction.chapterLabel,
        'titleName': extraction.titleName,
        'next': extraction.next?.url,
        'prev': extraction.prev?.url,
      },
    if (title != null)
      'title': {
        'name': title.name,
        'chapters': title.chapters.length,
        'listPages': title.listPages.length,
        'pager': title.pager == null
            ? null
            : {'count': title.pager!.count, 'current': title.pager!.current},
      },
  };
}
