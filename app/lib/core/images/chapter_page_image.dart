import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'page_image_fetcher.dart';

/// A chapter page loaded with the page's session (see [PageImageFetcher]).
/// Wrap it in [ResizeImage] so pages decode at display size.
@immutable
class ChapterPageImage extends ImageProvider<ChapterPageImage> {
  const ChapterPageImage({
    required this.url,
    required this.referer,
    required this.fetch,
    this.userAgent,
    this.attempt = 0,
  });

  final String url;
  final String referer;
  final String? userAgent;
  final PageImageFetcher fetch;

  /// Bumped by Retry so a failed load is not served from the cache.
  final int attempt;

  @override
  Future<ChapterPageImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    ChapterPageImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(decode),
    scale: 1,
    debugLabel: url,
  );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final uri = Uri.tryParse(url);
    if (uri == null) throw const PageImageException('Bad address');
    final bytes = await fetch(uri, referer: referer, userAgent: userAgent);
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is ChapterPageImage &&
      other.url == url &&
      other.referer == referer &&
      other.userAgent == userAgent &&
      other.attempt == attempt;

  @override
  int get hashCode => Object.hash(url, referer, userAgent, attempt);
}
