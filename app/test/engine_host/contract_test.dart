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

  test('series with list page buttons sample carries the pager (v6)', () {
    final analysis =
        (parseEngineMessage(
                  load('pager_title_analyzed.json'),
                  expectedNonce: nonce,
                )!
                as PageAnalyzed)
            .analysis;
    final title = analysis.title!;
    expect(title.pager, const ChapterPager(count: 3, current: 2));
    expect(title.listPages, isEmpty);
    expect(title.chapters.first.number, 14);
  });

  test('CHAPTER_LIST sample validates (v6)', () {
    final list =
        parseEngineMessage(load('chapter_list.json'), expectedNonce: nonce)!
            as ChapterList;
    expect(list.complete, isTrue);
    expect(list.chapters, isNotEmpty);
    expect(list.chapters.first.number, greaterThan(list.chapters.last.number!));
  });

  test('a pager past the list page limit is refused (v6)', () {
    final raw = load('pager_title_analyzed.json')! as Map<String, Object?>;
    final payload = raw['payload']! as Map<String, Object?>;
    final title = payload['title']! as Map<String, Object?>;
    title['pager'] = {'count': EngineLimits.maxListPages + 1, 'current': 1};
    expect(parseEngineMessage(raw, expectedNonce: nonce), isNull);
    title['pager'] = {'count': 3, 'current': 4};
    expect(parseEngineMessage(raw, expectedNonce: nonce), isNull);
  });

  test('text chapter sample carries reader-mode text (v9)', () {
    final parsed = parseEngineMessage(
      load('text_analyzed.json'),
      expectedNonce: nonce,
    );
    final analysis = (parsed! as PageAnalyzed).analysis;
    expect(analysis.kind, PageKind.chapterText);
    final text = analysis.text!;
    expect(text.html, startsWith('<p>Paragraph 1.'));
    expect(text.paragraphs, 24);
    expect(text.next, endsWith('chapter-41'));
    expect(text.prev, endsWith('chapter-39'));
  });
}
