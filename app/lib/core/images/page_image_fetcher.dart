import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Loads one page image as the page itself would: with the WebView's
/// cookies for the image host, the chapter page as Referer and the tab's
/// user agent (DECISIONS.md D6). No other headers, no other requests.
typedef PageImageFetcher = Future<Uint8List> Function(
  Uri url, {
  required String referer,
  String? userAgent,
});

/// Largest page image accepted. Long webtoon strips are big, but nothing
/// a page serves should be bigger than this.
const int maxPageImageBytes = 30 * 1024 * 1024;

const Duration pageImageTimeout = Duration(seconds: 30);

class PageImageException implements Exception {
  const PageImageException(this.message);

  final String message;

  @override
  String toString() => 'PageImageException: $message';
}

/// Whether [bytes] start like an image format Flutter decodes: JPEG, PNG,
/// GIF, WebP, BMP or AVIF/HEIF. Pages are untrusted (CLAUDE.md rule 5).
bool looksLikeImage(Uint8List bytes) {
  bool startsWith(List<int> prefix, [int offset = 0]) {
    if (bytes.length < offset + prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[offset + i] != prefix[i]) return false;
    }
    return true;
  }

  return startsWith([0xFF, 0xD8, 0xFF]) ||
      startsWith([0x89, 0x50, 0x4E, 0x47]) ||
      startsWith([0x47, 0x49, 0x46, 0x38]) ||
      (startsWith([0x52, 0x49, 0x46, 0x46]) &&
          startsWith([0x57, 0x45, 0x42, 0x50], 8)) ||
      startsWith([0x42, 0x4D]) ||
      startsWith([0x66, 0x74, 0x79, 0x70], 4);
}

/// The real fetcher, used on devices.
Future<Uint8List> fetchPageImage(
  Uri url, {
  required String referer,
  String? userAgent,
}) async {
  if (url.scheme != 'https' && url.scheme != 'http') {
    throw const PageImageException('Not a web address');
  }
  // The web build cannot send a site's referer; it shows covers and pages
  // through the browser's own image loading instead (D32).
  if (kIsWeb) throw const PageImageException('Not available on the web');
  final cookies = await CookieManager.instance().getCookies(
    url: WebUri.uri(url),
  );
  final agent = userAgent ?? await InAppWebViewController.getDefaultUserAgent();

  final client = HttpClient()..connectionTimeout = pageImageTimeout;
  try {
    final request = await client.getUrl(url).timeout(pageImageTimeout);
    request.headers
      ..set(HttpHeaders.refererHeader, referer)
      ..set(HttpHeaders.userAgentHeader, agent)
      ..set(
        HttpHeaders.acceptHeader,
        'image/avif,image/webp,image/*,*/*;q=0.8',
      );
    if (cookies.isNotEmpty) {
      request.headers.set(
        HttpHeaders.cookieHeader,
        cookies.map((cookie) => '${cookie.name}=${cookie.value}').join('; '),
      );
    }
    final response = await request.close().timeout(pageImageTimeout);
    if (response.statusCode != HttpStatus.ok) {
      throw PageImageException('The site answered ${response.statusCode}');
    }
    if (response.contentLength > maxPageImageBytes) {
      throw const PageImageException('Image too large');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(pageImageTimeout)) {
      builder.add(chunk);
      if (builder.length > maxPageImageBytes) {
        throw const PageImageException('Image too large');
      }
    }
    final bytes = builder.takeBytes();
    if (!looksLikeImage(bytes)) {
      throw const PageImageException('Not an image');
    }
    return bytes;
  } on TimeoutException {
    throw const PageImageException('The site took too long');
  } on SocketException {
    throw const PageImageException('No connection');
  } finally {
    client.close(force: true);
  }
}

/// The fetcher the reader uses; tests replace it.
final pageImageFetcherProvider = Provider<PageImageFetcher>(
  (ref) => fetchPageImage,
);
