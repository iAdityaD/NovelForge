import 'engine_models.dart';
import 'protocol.dart';

/// A validated message from the engine. Anything that does not validate is
/// dropped by [parseEngineMessage]: pages are untrusted (CLAUDE.md rule 5).
sealed class EngineMessage {
  const EngineMessage();
}

final class EngineReady extends EngineMessage {
  const EngineReady({required this.engineVersion, required this.url});

  final String engineVersion;
  final String url;
}

final class PageAnalyzed extends EngineMessage {
  const PageAnalyzed(this.analysis);

  final PageAnalysis analysis;
}

final class ExtractionUpdated extends EngineMessage {
  const ExtractionUpdated({
    required this.url,
    required this.seq,
    required this.extraction,
    required this.timingMs,
  });

  final String url;
  final int seq;
  final ChapterExtraction extraction;
  final double timingMs;
}

final class EngineError extends EngineMessage {
  const EngineError({required this.message, required this.stage});

  final String message;
  final String stage;
}

/// Thrown inside the parser for any invalid field; never escapes it.
final class _Invalid implements Exception {
  const _Invalid();
}

Map<String, Object?> _map(Object? value) {
  if (value is! Map) throw const _Invalid();
  for (final key in value.keys) {
    if (key is! String) throw const _Invalid();
  }
  return value.cast<String, Object?>();
}

String _string(Object? value, {int max = EngineLimits.maxStringLength}) {
  if (value is! String || value.length > max) throw const _Invalid();
  return value;
}

String? _optionalString(Object? value) => value == null ? null : _string(value);

/// Only web URLs: pages may not hand the app javascript:, file: or intent:.
String _webUrl(Object? value) {
  final text = _string(value, max: EngineLimits.maxUrlLength);
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty) {
    throw const _Invalid();
  }
  return text;
}

/// Image URLs may also be inline data: images.
String _imageUrl(Object? value) {
  final text = _string(value, max: EngineLimits.maxUrlLength);
  if (text.startsWith('data:image/')) return text;
  return _webUrl(text);
}

int _int(Object? value, {int min = 0, int max = 1 << 31}) {
  if (value is! num || !value.isFinite || value != value.roundToDouble()) {
    throw const _Invalid();
  }
  final result = value.toInt();
  if (result < min || result > max) throw const _Invalid();
  return result;
}

int? _optionalInt(Object? value) => value == null ? null : _int(value);

double _number(Object? value, {double min = 0, double max = 1e9}) {
  if (value is! num || !value.isFinite) throw const _Invalid();
  final result = value.toDouble();
  if (result < min || result > max) throw const _Invalid();
  return result;
}

bool _bool(Object? value) {
  if (value is! bool) throw const _Invalid();
  return value;
}

List<Object?> _list(Object? value, int max) {
  if (value is! List || value.length > max) throw const _Invalid();
  return value;
}

NavLink? _navLink(Object? value) {
  if (value == null) return null;
  final map = _map(value);
  return NavLink(
    url: _webUrl(map['url']),
    confidence: _number(map['confidence'], max: 1),
  );
}

ChapterExtraction _extraction(Object? value) {
  final map = _map(value);
  final pages = [
    for (final entry in _list(map['pages'], EngineLimits.maxImages))
      () {
        final page = _map(entry);
        return ChapterPage(
          index: _int(page['index'], max: EngineLimits.maxImages * 4),
          url: _imageUrl(page['url']),
          width: _optionalInt(page['width']),
          height: _optionalInt(page['height']),
          uncertain: _bool(page['uncertain']),
        );
      }(),
  ];
  final dropped = [
    for (final entry in _list(map['dropped'], EngineLimits.maxImages))
      () {
        final image = _map(entry);
        final reason = DropReason.fromWire(image['reason']);
        if (reason == null) throw const _Invalid();
        return DroppedImage(url: _imageUrl(image['url']), reason: reason);
      }(),
  ];
  final unsupported = map['unsupportedReason'];
  if (unsupported != null && unsupported != 'canvas') throw const _Invalid();
  final chapterNumber = map['chapterNumber'];
  return ChapterExtraction(
    titleName: _optionalString(map['titleName']),
    chapterLabel: _optionalString(map['chapterLabel']),
    chapterNumber: chapterNumber == null
        ? null
        : _number(chapterNumber, min: -1e6, max: 1e6),
    pages: pages,
    dropped: dropped,
    pendingCount: _int(map['pendingCount'], max: EngineLimits.maxImages * 4),
    omittedCount: _int(map['omittedCount'], max: 1 << 20),
    next: _navLink(map['next']),
    prev: _navLink(map['prev']),
    chapterList: _navLink(map['chapterList']),
    unsupportedReason: unsupported as String?,
  );
}

TitleInfo _title(Object? value) {
  final map = _map(value);
  final cover = map['coverUrl'];
  return TitleInfo(
    name: _string(map['name']),
    coverUrl: cover == null ? null : _webUrl(cover),
    chapters: [
      for (final entry in _list(map['chapters'], EngineLimits.maxChapters))
        () {
          final chapter = _map(entry);
          final number = chapter['number'];
          return TitleChapterLink(
            url: _webUrl(chapter['url']),
            label: _string(chapter['label']),
            number: number == null
                ? null
                : _number(number, min: -1e6, max: 1e6),
          );
        }(),
    ],
  );
}

PageAnalysis _analysis(Map<String, Object?> payload) {
  final kind = PageKind.fromWire(payload['kind']);
  if (kind == null) throw const _Invalid();
  final rawConfidence = _map(payload['confidence']);
  final confidence = <PageKind, double>{};
  for (final entry in rawConfidence.entries) {
    final entryKind = PageKind.fromWire(entry.key);
    if (entryKind == null) throw const _Invalid();
    confidence[entryKind] = _number(entry.value, max: 1);
  }
  final extraction = payload['extraction'];
  final paragraphs = payload['textParagraphs'];
  final title = payload['title'];
  return PageAnalysis(
    url: _webUrl(payload['url']),
    seq: _int(payload['seq']),
    kind: kind,
    confidence: confidence,
    signals: [
      for (final signal in _list(payload['signals'], EngineLimits.maxSignals))
        _string(signal),
    ],
    extraction: extraction == null ? null : _extraction(extraction),
    textParagraphs: paragraphs == null ? null : _int(paragraphs),
    title: title == null ? null : _title(title),
    timingMs: _number(payload['timingMs'], max: 60000),
  );
}

/// Validates a raw handler argument. Returns null for anything that is not
/// a well-formed message of this protocol version carrying [expectedNonce].
EngineMessage? parseEngineMessage(
  Object? raw, {
  required String expectedNonce,
}) {
  try {
    final message = _map(raw);
    if (message['v'] != protocolVersion) return null;
    if (message['tabNonce'] != expectedNonce) return null;
    final payload = _map(message['payload']);
    return switch (message['type']) {
      'READY' => EngineReady(
        engineVersion: _string(payload['engineVersion'], max: 64),
        url: _string(payload['url'], max: EngineLimits.maxUrlLength),
      ),
      'PAGE_ANALYZED' => PageAnalyzed(_analysis(payload)),
      'EXTRACTION_UPDATED' => ExtractionUpdated(
        url: _webUrl(payload['url']),
        seq: _int(payload['seq']),
        extraction: _extraction(payload['extraction']),
        timingMs: _number(payload['timingMs'], max: 60000),
      ),
      'ENGINE_ERROR' => EngineError(
        message: _string(payload['message']),
        stage: _string(payload['stage'], max: 64),
      ),
      _ => null,
    };
  } on _Invalid {
    return null;
  }
}
