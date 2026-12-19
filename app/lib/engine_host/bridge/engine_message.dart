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

/// What the "Fix this page" picker has selected (v5).
final class PickerResult extends EngineMessage {
  const PickerResult({
    required this.step,
    required this.selector,
    required this.imageCount,
    required this.label,
    this.href,
  });

  final PickerStep step;

  /// A CSS selector matching exactly the picked element, or null when
  /// nothing is picked yet.
  final String? selector;
  final int imageCount;
  final String label;

  /// For a link picked as next / previous.
  final String? href;
}

/// Every chapter collected through the list's page buttons (v6).
final class ChapterList extends EngineMessage {
  const ChapterList({
    required this.url,
    required this.chapters,
    required this.complete,
  });

  final String url;

  /// Newest first.
  final List<TitleChapterLink> chapters;

  /// False when a list page did not load in time.
  final bool complete;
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

/// A URL on the same site as [pageUrl]; the app may load these on its own
/// (chapter parts, chapter list pages), so a page cannot point elsewhere.
String _sameSiteUrl(Object? value, String pageUrl) {
  final text = _webUrl(value);
  if (_siteOf(Uri.parse(text).host) != _siteOf(Uri.parse(pageUrl).host)) {
    throw const _Invalid();
  }
  return text;
}

String _siteOf(String host) {
  final labels = host.toLowerCase().split('.');
  if (labels.length <= 2) return labels.join('.');
  final take =
      labels.last.length == 2 &&
          const {
            'co',
            'com',
            'net',
            'org',
            'gov',
            'edu',
            'ac',
          }.contains(labels[labels.length - 2])
      ? 3
      : 2;
  return labels.sublist(labels.length - take).join('.');
}

ChapterParts? _parts(Object? value, String pageUrl) {
  if (value == null) return null;
  final map = _map(value);
  final urls = [
    for (final url in _list(map['urls'], EngineLimits.maxChapterParts))
      _sameSiteUrl(url, pageUrl),
  ];
  if (urls.length < 2) throw const _Invalid();
  return ChapterParts(
    current: _int(map['current'], min: 1, max: urls.length),
    urls: urls,
  );
}

bool _flag(Object? value) => value == null ? false : _bool(value);

ChapterExtraction _extraction(Object? value, String pageUrl) {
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
    nextClick: _flag(map['nextClick']),
    prevClick: _flag(map['prevClick']),
    parts: _parts(map['pagination'], pageUrl),
    unsupportedReason: unsupported as String?,
  );
}

List<TitleChapterLink> _chapters(Object? value) => [
  for (final entry in _list(value, EngineLimits.maxChapters))
    () {
      final chapter = _map(entry);
      final number = chapter['number'];
      return TitleChapterLink(
        url: _webUrl(chapter['url']),
        label: _string(chapter['label']),
        number: number == null ? null : _number(number, min: -1e6, max: 1e6),
      );
    }(),
];

ChapterPager? _pager(Object? value) {
  if (value == null) return null;
  final map = _map(value);
  final count = _int(map['count'], min: 2, max: EngineLimits.maxListPages);
  return ChapterPager(
    count: count,
    current: _int(map['current'], min: 1, max: count),
  );
}

TitleInfo _title(Object? value, String pageUrl) {
  final map = _map(value);
  final cover = map['coverUrl'];
  final listPages = map['listPages'];
  return TitleInfo(
    name: _string(map['name']),
    coverUrl: cover == null ? null : _webUrl(cover),
    chapters: _chapters(map['chapters']),
    listPages: listPages == null
        ? const []
        : [
            for (final url in _list(listPages, EngineLimits.maxListPages))
              _sameSiteUrl(url, pageUrl),
          ],
    tags: map['tags'] == null
        ? const []
        : [
            for (final tag in _list(map['tags'], EngineLimits.maxTitleTags))
              _string(tag, max: EngineLimits.maxTagLength).trim(),
          ],
    pager: _pager(map['pager']),
  );
}

LearnedRecipe? _learned(Object? value) {
  if (value == null) return null;
  final map = _map(value);
  String? field(String name) {
    final selector = map[name];
    return selector == null
        ? null
        : _string(selector, max: EngineLimits.maxSelectorLength);
  }

  final recipe = LearnedRecipe(
    pages: field('pages'),
    next: field('next'),
    prev: field('prev'),
    chapters: field('chapters'),
  );
  if (recipe.toWire().isEmpty) throw const _Invalid();
  return recipe;
}

RuleState? _ruleState(Object? value) {
  if (value == null) return null;
  return RuleState.fromWire(value) ?? (throw const _Invalid());
}

PickerResult _pickerResult(Map<String, Object?> payload) {
  final step = PickerStep.fromWire(payload['step']);
  if (step == null) throw const _Invalid();
  final selector = payload['selector'];
  final href = payload['href'];
  return PickerResult(
    step: step,
    selector: selector == null
        ? null
        : _string(selector, max: EngineLimits.maxSelectorLength),
    imageCount: _int(payload['imageCount'], max: EngineLimits.maxImages * 4),
    label: _string(payload['label']),
    href: href == null ? null : _webUrl(href),
  );
}

TextChapter _text(Object? value) {
  final map = _map(value);
  final html = map['html'];
  final number = map['chapterNumber'];
  final next = map['next'];
  final prev = map['prev'];
  return TextChapter(
    html: html == null
        ? null
        : _string(html, max: EngineLimits.maxTextHtmlLength),
    tooLong: map['tooLong'] == true,
    paragraphs: _int(map['paragraphs'], max: 100000),
    titleName: _optionalString(map['titleName']),
    chapterLabel: _optionalString(map['chapterLabel']),
    chapterNumber: number == null ? null : _number(number, max: 100000),
    next: next == null ? null : _webUrl(next),
    prev: prev == null ? null : _webUrl(prev),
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
  final text = payload['text'];
  final title = payload['title'];
  final url = _webUrl(payload['url']);
  return PageAnalysis(
    url: url,
    seq: _int(payload['seq']),
    kind: kind,
    confidence: confidence,
    signals: [
      for (final signal in _list(payload['signals'], EngineLimits.maxSignals))
        _string(signal),
    ],
    extraction: extraction == null ? null : _extraction(extraction, url),
    textParagraphs: paragraphs == null ? null : _int(paragraphs),
    text: text == null || kind != PageKind.chapterText ? null : _text(text),
    title: title == null ? null : _title(title, url),
    rule: _ruleState(payload['rule']),
    learned: _learned(payload['learned']),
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
      'EXTRACTION_UPDATED' => () {
        final url = _webUrl(payload['url']);
        return ExtractionUpdated(
          url: url,
          seq: _int(payload['seq']),
          extraction: _extraction(payload['extraction'], url),
          timingMs: _number(payload['timingMs'], max: 60000),
        );
      }(),
      'PICKER_RESULT' => _pickerResult(payload),
      'CHAPTER_LIST' => ChapterList(
        url: _webUrl(payload['url']),
        chapters: _chapters(payload['chapters']),
        complete: _bool(payload['complete']),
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
