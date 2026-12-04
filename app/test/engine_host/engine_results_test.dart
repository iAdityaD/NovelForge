import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/engine_host/reader_offer.dart';

PageAnalysis analysis({
  String url = 'https://read.test/ch-1',
  int seq = 1,
  PageKind kind = PageKind.chapterImages,
  double confidence = 0.9,
  int pages = 3,
  String? unsupported,
}) => PageAnalysis(
  url: url,
  seq: seq,
  kind: kind,
  confidence: {kind: confidence},
  extraction: ChapterExtraction(
    pages: [
      for (var i = 0; i < pages; i++)
        ChapterPage(index: i, url: 'https://cdn.test/$i.jpg'),
    ],
    unsupportedReason: unsupported,
  ),
);

void main() {
  late ProviderContainer container;
  EngineResults results() => container.read(engineResultsProvider.notifier);
  TabEngineState? stateOf(String id) =>
      container.read(engineResultsProvider)[id];

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  const ready = EngineReady(
    engineVersion: '0.1.0',
    url: 'https://read.test/ch-1',
  );

  test('ignores analyses until the page says READY', () {
    results().onNavigationStarted('t', 'https://read.test/ch-1');
    results().onMessage('t', PageAnalyzed(analysis()));
    expect(stateOf('t')?.analysis, isNull);

    results().onMessage('t', ready);
    results().onMessage('t', PageAnalyzed(analysis()));
    expect(stateOf('t')?.analysis?.seq, 1);
  });

  test('keeps the newest analysis and applies extraction updates', () {
    results()
      ..onMessage('t', ready)
      ..onMessage('t', PageAnalyzed(analysis(seq: 2)))
      ..onMessage('t', PageAnalyzed(analysis(seq: 1, pages: 9)));
    expect(stateOf('t')?.analysis?.extraction?.pages, hasLength(3));

    results().onMessage(
      't',
      ExtractionUpdated(
        url: 'https://read.test/ch-1',
        seq: 3,
        extraction: analysis(pages: 5).extraction!,
        timingMs: 2,
      ),
    );
    expect(stateOf('t')?.analysis?.extraction?.pages, hasLength(5));
  });

  test('navigation resets and forget removes the tab', () {
    results()
      ..onMessage('t', ready)
      ..onMessage('t', PageAnalyzed(analysis()))
      ..onNavigationStarted('t', 'https://read.test/ch-2');
    expect(stateOf('t')?.analysis, isNull);
    results().forget('t');
    expect(stateOf('t'), isNull);
  });

  group('readerOfferFor', () {
    TabEngineState stateWith(PageAnalysis value) =>
        TabEngineState(ready: true, analysis: value);

    test('offers confident image chapters', () {
      final offer = readerOfferFor(stateWith(analysis()));
      expect(offer?.pageCount, 3);
      expect(offer?.isConfident, isTrue);
    });

    test('asks instead of announcing between 50 and 80 percent', () {
      final offer = readerOfferFor(stateWith(analysis(confidence: 0.6)));
      expect(offer, isNotNull);
      expect(offer!.isConfident, isFalse);
    });

    test(
      'does not offer low confidence, single images, canvas or listings',
      () {
        expect(readerOfferFor(stateWith(analysis(confidence: 0.4))), isNull);
        expect(readerOfferFor(stateWith(analysis(pages: 1))), isNull);
        expect(
          readerOfferFor(stateWith(analysis(unsupported: 'canvas'))),
          isNull,
        );
        expect(
          readerOfferFor(stateWith(analysis(kind: PageKind.listing))),
          isNull,
        );
        expect(readerOfferFor(null), isNull);
      },
    );
  });
}
