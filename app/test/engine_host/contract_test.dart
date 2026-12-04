import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';

/// Parses real engine messages saved by engine/tests/unit/contract.test.ts,
/// so the Dart validator and the TypeScript payloads can't drift apart.
void main() {
  Object? load(String name) =>
      jsonDecode(File('../engine/contract/$name').readAsStringSync());
  const nonce = 'contract-nonce-0123456789';

  test('PAGE_ANALYZED sample validates', () {
    final parsed = parseEngineMessage(
      load('page_analyzed.json'),
      expectedNonce: nonce,
    );
    expect(parsed, isA<PageAnalyzed>());
    final analysis = (parsed! as PageAnalyzed).analysis;
    expect(analysis.kind, PageKind.chapterImages);
    expect(analysis.extraction!.pages, isNotEmpty);
    expect(analysis.extraction!.dropped, isNotEmpty);
  });

  test('EXTRACTION_UPDATED sample validates', () {
    final parsed = parseEngineMessage(
      load('extraction_updated.json'),
      expectedNonce: nonce,
    );
    expect(parsed, isA<ExtractionUpdated>());
    expect((parsed! as ExtractionUpdated).extraction.pages, isNotEmpty);
  });

  test('title page sample validates with name, cover and chapters', () {
    final parsed = parseEngineMessage(
      load('title_analyzed.json'),
      expectedNonce: nonce,
    );
    final analysis = (parsed! as PageAnalyzed).analysis;
    expect(analysis.kind, PageKind.titleDetails);
    expect(analysis.title!.name, 'Moon River');
    expect(analysis.title!.coverUrl, endsWith('moon-river.webp'));
    expect(analysis.title!.chapters, hasLength(12));
    expect(analysis.title!.chapters.first.number, 12);
  });
}
