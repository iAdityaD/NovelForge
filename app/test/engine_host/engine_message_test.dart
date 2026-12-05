import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';

const nonce = 'test-nonce-0123456789abcd';

Map<String, Object?> message(String type, Map<String, Object?> payload) => {
  'v': protocolVersion,
  'type': type,
  'tabNonce': nonce,
  'payload': payload,
};

Map<String, Object?> extraction({List<Object?>? pages}) => {
  'pages':
      pages ??
      [
        {'index': 0, 'url': 'https://cdn.test/1.jpg', 'uncertain': false},
        {
          'index': 1,
          'url': 'https://cdn.test/2.jpg',
          'width': 800,
          'height': 1200,
          'uncertain': true,
        },
      ],
  'dropped': [
    {'url': 'https://ads.test/a.gif', 'reason': 'ad_size'},
  ],
  'pendingCount': 0,
  'omittedCount': 0,
  'next': {'url': 'https://read.test/ch-2', 'confidence': 0.9},
};

Map<String, Object?> analyzed({Object? url, Object? extractionValue}) =>
    message('PAGE_ANALYZED', {
      'url': url ?? 'https://read.test/ch-1',
      'seq': 1,
      'kind': 'chapter_images',
      'confidence': {'chapter_images': 0.9, 'other': 0.1},
      'signals': ['pages:2'],
      'extraction': extractionValue ?? extraction(),
      'timingMs': 3.5,
    });

EngineMessage? parse(Object? raw) =>
    parseEngineMessage(raw, expectedNonce: nonce);

void main() {
  test('parses READY', () {
    final parsed = parse(
      message('READY', {'engineVersion': '0.1.0', 'url': 'https://a.test/'}),
    );
    expect(parsed, isA<EngineReady>());
  });

  test('parses PAGE_ANALYZED with its extraction', () {
    final parsed = parse(analyzed());
    expect(parsed, isA<PageAnalyzed>());
    final analysis = (parsed! as PageAnalyzed).analysis;
    expect(analysis.kind, PageKind.chapterImages);
    expect(analysis.kindConfidence, 0.9);
    final pages = analysis.extraction!.pages;
    expect(pages.map((page) => page.url), [
      'https://cdn.test/1.jpg',
      'https://cdn.test/2.jpg',
    ]);
    expect(pages.last.uncertain, isTrue);
    expect(analysis.extraction!.dropped.single.reason, DropReason.adSize);
    expect(analysis.extraction!.next?.url, 'https://read.test/ch-2');
  });

  test('parses what a page learned (v8) and saves it back', () {
    final parsed = parse({
      ...analyzed(),
      'payload': {
        ...(analyzed()['payload']! as Map<String, Object?>),
        'learned': {'pages': 'div.strip', 'next': 'a.btn-next'},
      },
    });
    final learned = (parsed! as PageAnalyzed).analysis.learned!;
    expect(learned.toWire(), {'pages': 'div.strip', 'next': 'a.btn-next'});
    expect(LearnedRecipe.fromSaved(learned.toSaved()), learned);
    expect(LearnedRecipe.fromSaved('{"pages": 3}'), isNull);
    expect(LearnedRecipe.fromSaved('not json'), isNull);
  });

  test('parses EXTRACTION_UPDATED and ENGINE_ERROR', () {
    expect(
      parse(
        message('EXTRACTION_UPDATED', {
          'url': 'https://read.test/ch-1',
          'seq': 2,
          'extraction': extraction(),
          'timingMs': 1,
        }),
      ),
      isA<ExtractionUpdated>(),
    );
    expect(
      parse(message('ENGINE_ERROR', {'message': 'x', 'stage': 'analyze'})),
      isA<EngineError>(),
    );
  });

  group('rejects', () {
    final cases = <String, Object?>{
      'a non-map': 'READY',
      'a wrong nonce': {...analyzed(), 'tabNonce': 'other-nonce-0123456789'},
      'an old protocol version': {...analyzed(), 'v': 1},
      'an unknown type': message('HELLO', {}),
      'a javascript: page URL': analyzed(url: 'javascript:alert(1)'),
      'an intent: next link': analyzed(
        extractionValue: {
          ...extraction(),
          'next': {'url': 'intent://x', 'confidence': 1},
        },
      ),
      'a file: image': analyzed(
        extractionValue: extraction(
          pages: [
            {'index': 0, 'url': 'file:///sdcard/x.jpg', 'uncertain': false},
          ],
        ),
      ),
      'an oversized URL': analyzed(
        url: 'https://read.test/${'a' * EngineLimits.maxUrlLength}',
      ),
      'too many pages': analyzed(
        extractionValue: extraction(
          pages: List.generate(
            EngineLimits.maxImages + 1,
            (i) => {
              'index': i,
              'url': 'https://cdn.test/$i.jpg',
              'uncertain': false,
            },
          ),
        ),
      ),
      'a string page index': analyzed(
        extractionValue: extraction(
          pages: [
            {'index': '0', 'url': 'https://cdn.test/1.jpg', 'uncertain': false},
          ],
        ),
      ),
      'a fractional page index': analyzed(
        extractionValue: extraction(
          pages: [
            {'index': 0.5, 'url': 'https://cdn.test/1.jpg', 'uncertain': false},
          ],
        ),
      ),
      'a confidence above 1': {
        ...analyzed(),
        'payload': {
          ...(analyzed()['payload']! as Map<String, Object?>),
          'confidence': {'chapter_images': 4},
        },
      },
      'a learned selector that is too long (v8)': {
        ...analyzed(),
        'payload': {
          ...(analyzed()['payload']! as Map<String, Object?>),
          'learned': {'pages': 'div ' * 200},
        },
      },
      'an empty learned recipe (v8)': {
        ...analyzed(),
        'payload': {
          ...(analyzed()['payload']! as Map<String, Object?>),
          'learned': <String, Object?>{},
        },
      },
      'an unknown drop reason': analyzed(
        extractionValue: {
          ...extraction(),
          'dropped': [
            {'url': 'https://ads.test/a.gif', 'reason': 'because'},
          ],
        },
      ),
    };
    for (final MapEntry(key: label, value: raw) in cases.entries) {
      test(label, () => expect(parse(raw), isNull));
    }
  });
}
