import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'filter_download.g.dart';

/// Result of asking a list's server for a newer copy.
sealed class FilterDownload {
  const FilterDownload();
}

/// The server's copy is the one we have (HTTP 304).
class FilterNotModified extends FilterDownload {
  const FilterNotModified();
}

class FilterDownloaded extends FilterDownload {
  const FilterDownloaded({required this.content, this.etag, this.lastModified});

  final String content;
  final String? etag;
  final String? lastModified;
}

class FilterDownloadException implements Exception {
  const FilterDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

typedef FilterDownloader = Future<FilterDownload> Function(
  Uri url, {
  String? etag,
  String? lastModified,
});

/// Lists larger than this are refused (EasyList is about 2 MB).
const int maxFilterListBytes = 12 * 1024 * 1024;

/// Fetches a filter list, sending no cookies and nothing about the user;
/// only `If-None-Match` / `If-Modified-Since` so unchanged lists cost no
/// download.
Future<FilterDownload> downloadFilterList(
  Uri url, {
  String? etag,
  String? lastModified,
}) async {
  // Browsers block reading other sites' files; lists update in the app.
  if (kIsWeb) {
    throw const FilterDownloadException('Lists update in the Android app');
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'NovelForge';
  try {
    final request = await client.getUrl(url);
    if (etag != null) request.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
    if (lastModified != null) {
      request.headers.set(HttpHeaders.ifModifiedSinceHeader, lastModified);
    }
    final response = await request.close().timeout(const Duration(seconds: 60));
    if (response.statusCode == HttpStatus.notModified) {
      await response.drain<void>();
      return const FilterNotModified();
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw FilterDownloadException('Server answered ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 60))) {
      bytes.add(chunk);
      if (bytes.length > maxFilterListBytes) {
        throw const FilterDownloadException('List is too large');
      }
    }
    final content = utf8.decode(bytes.takeBytes(), allowMalformed: true);
    if (!looksLikeFilterList(content)) {
      throw const FilterDownloadException('Not a filter list');
    }
    return FilterDownloaded(
      content: content,
      etag: response.headers.value(HttpHeaders.etagHeader),
      lastModified: response.headers.value(HttpHeaders.lastModifiedHeader),
    );
  } on SocketException {
    throw const FilterDownloadException('No connection');
  } on TimeoutException {
    throw const FilterDownloadException('Timed out');
  } on HttpException catch (error) {
    throw FilterDownloadException(error.message);
  } finally {
    client.close(force: true);
  }
}

/// Adblock Plus lists start with a `[Adblock Plus …]` header.
bool looksLikeFilterList(String content) =>
    content.trimLeft().startsWith('[Adblock') ||
    content.trimLeft().startsWith('! Title:');

@Riverpod(keepAlive: true)
FilterDownloader filterDownloader(Ref ref) => downloadFilterList;
