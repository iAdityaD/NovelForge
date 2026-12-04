import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';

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
    expect(analysis.title!.tags, ['Fantasy', 'Romance']);
  });

  test('split chapter sample carries its parts (v4)', () {
    final parsed = parseEngineMessage(
      load('split_chapter_analyzed.json'),
      expectedNonce: nonce,
    );
    final parts = (parsed! as PageAnalyzed).analysis.extraction!.parts!;
    expect(parts.current, 2);
    expect(parts.urls, hasLength(5));
    expect(parts.urls.first, endsWith('chapter-12?page=1'));
  });

  test('button-only navigation sample (v4)', () {
    final parsed = parseEngineMessage(
      load('button_nav_analyzed.json'),
      expectedNonce: nonce,
    );
    final extraction = (parsed! as PageAnalyzed).analysis.extraction!;
    expect(extraction.next, isNull);
    expect(extraction.nextClick, isTrue);
    expect(extraction.prevClick, isTrue);
  });

  test('series with chapter list pages sample (v4)', () {
    final parsed = parseEngineMessage(
      load('paged_title_analyzed.json'),
      expectedNonce: nonce,
    );
    final title = (parsed! as PageAnalyzed).analysis.title!;
    expect(title.listPages, hasLength(2));
  });

  test('parts and list pages on another site are refused', () {
    final raw = load('split_chapter_analyzed.json')! as Map<String, Object?>;
    final payload = raw['payload']! as Map<String, Object?>;
    final extraction = payload['extraction']! as Map<String, Object?>;
    final pagination = extraction['pagination']! as Map<String, Object?>;
    final urls = [...pagination['urls']! as List<Object?>]
      ..[3] = 'https://evil.test/collect';
    pagination['urls'] = urls;
    expect(parseEngineMessage(raw, expectedNonce: nonce), isNull);
  });

  test('rule applied sample carries the rule state (v5)', () {
    final parsed = parseEngineMessage(
      load('rule_analyzed.json'),
      expectedNonce: nonce,
    );
    final analysis = (parsed! as PageAnalyzed).analysis;
    expect(analysis.rule, RuleState.applied);
    expect(analysis.kind, PageKind.chapterImages);
  });

  test('PICKER_RESULT samples validate (v5)', () {
    final content =
        parseEngineMessage(load('picker_result.json'), expectedNonce: nonce)!
            as PickerResult;
    expect(content.step, PickerStep.content);
    expect(content.selector, '#reader');
    expect(content.imageCount, 12);
    final next =
        parseEngineMessage(
              load('picker_next_result.json'),
              expectedNonce: nonce,
            )!
            as PickerResult;
    expect(next.step, PickerStep.next);
    expect(next.href, 'https://example.test/series/ch-2');
  });
}
