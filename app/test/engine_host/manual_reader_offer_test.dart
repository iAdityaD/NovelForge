import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/engine_host/reader_offer.dart';

import 'engine_results_test.dart' show analysis;

TabEngineState stateWith(PageAnalysis analysis) =>
    TabEngineState(url: analysis.url, ready: true, analysis: analysis);

void main() {
  test('the reader toggle opens pages the chip was not sure about', () {
    final unsure = stateWith(analysis(confidence: 0.3, pages: 1));
    expect(readerOfferFor(unsure), isNull);
    expect(manualReaderOfferFor(unsure)?.pageCount, 1);
  });

  test('the reader toggle has nothing to open without pages or text', () {
    expect(manualReaderOfferFor(null), isNull);
    expect(manualReaderOfferFor(const TabEngineState()), isNull);
    expect(
      manualReaderOfferFor(stateWith(analysis(pages: 0, confidence: 0.2))),
      isNull,
    );
    expect(
      manualReaderOfferFor(stateWith(analysis(unsupported: 'canvas'))),
      isNull,
    );
  });
}
