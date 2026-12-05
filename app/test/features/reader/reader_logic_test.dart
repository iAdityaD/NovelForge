import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/core/images/page_image_fetcher.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/features/reader/state/reader_chapter.dart';
import 'package:novelforge/features/reader/state/vertical_layout.dart';

PageAnalysis chapterAt(String url, {int pages = 3, String? next}) =>
    PageAnalysis(
      url: url,
      seq: 1,
      kind: PageKind.chapterImages,
      confidence: const {PageKind.chapterImages: 0.9},
      extraction: ChapterExtraction(
        titleName: 'Title',
        chapterNumber: 12,
        pages: [
          for (var i = 0; i < pages; i++)
            ChapterPage(index: i, url: '$url/$i.jpg', width: 800, height: 1200),
        ],
        next: next == null ? null : NavLink(url: next, confidence: 0.9),
      ),
    );

void main() {
  group('ReaderChapter', () {
    test('reads pages, labels and links from the analysis', () {
      final chapter = ReaderChapter.fromAnalysis(
        chapterAt('https://read.test/ch-12', next: 'https://read.test/ch-13'),
      )!;
      expect(chapter.pages, hasLength(3));
      expect(chapter.chapterLabel, 'Chapter 12');
      expect(chapter.heading, 'Title');
      expect(chapter.nextUrl, 'https://read.test/ch-13');
    });

    test('nothing to read on text, canvas or empty pages', () {
      expect(ReaderChapter.fromAnalysis(null), isNull);
      expect(
        ReaderChapter.fromAnalysis(chapterAt('https://read.test/', pages: 0)),
        isNull,
      );
      const text = PageAnalysis(
        url: 'https://read.test/novel',
        seq: 1,
        kind: PageKind.chapterText,
        confidence: {PageKind.chapterText: 0.9},
        textParagraphs: 40,
      );
      expect(ReaderChapter.fromAnalysis(text), isNull);
    });

    test('updates follow the same page, or the chapter the user asked for', () {
      final current = ReaderChapter.fromAnalysis(
        chapterAt('https://read.test/ch-12'),
      );
      final morePages = chapterAt('https://read.test/ch-12', pages: 5);
      final elsewhere = chapterAt('https://ads.test/landing');

      expect(
        chapterAfterUpdate(
          current: current,
          pendingUrl: null,
          analysis: morePages,
        )?.pages,
        hasLength(5),
      );
      // A redirect the user did not ask for is ignored.
      expect(
        chapterAfterUpdate(
          current: current,
          pendingUrl: null,
          analysis: elsewhere,
        ),
        isNull,
      );
      expect(
        chapterAfterUpdate(
          current: current,
          pendingUrl: 'https://read.test/ch-13',
          analysis: chapterAt('https://read.test/ch-13'),
        )?.url,
        'https://read.test/ch-13',
      );
      // While waiting, a late update of the old chapter doesn't count.
      expect(
        chapterAfterUpdate(
          current: current,
          pendingUrl: 'https://read.test/ch-13',
          analysis: morePages,
        ),
        isNull,
      );
    });
  });

  group('mergePages', () {
    ChapterPage page(int n) =>
        ChapterPage(index: n, url: 'https://cdn.test/$n.jpg');
    List<int> numbers(List<ChapterPage> pages) => [
      for (final p in pages) int.parse(p.url.split('/').last.split('.').first),
    ];

    test('pages a reader dropped far from view stay, in their place', () {
      // Real-site case (MangaFire): scrolling on drops pages 1 to 5.
      final shown = [for (var n = 1; n <= 11; n++) page(n)];
      final latest = [for (var n = 6; n <= 12; n++) page(n)];
      final merged = mergePages(shown, latest);
      expect(numbers(merged), [for (var n = 1; n <= 12; n++) n]);
      expect(
        [for (final p in merged) p.index],
        [for (var i = 0; i < 12; i++) i],
      );
      expect(
        pendingAfterMerge(shown: 12, latestPages: 7, latestPending: 30),
        25,
      );
    });

    test(
      'a gap in the middle is kept and new pages go where the page puts them',
      () {
        final shown = [page(1), page(2), page(3), page(4)];
        final latest = [page(1), page(4), page(5)];
        expect(numbers(mergePages(shown, latest)), [1, 2, 3, 4, 5]);
        expect(numbers(mergePages(const [], latest)), [1, 4, 5]);
        expect(
          pendingAfterMerge(shown: 5, latestPages: 3, latestPending: 0),
          0,
        );
      },
    );
  });

  group('VerticalLayout', () {
    test('positions pages and finds the page at an offset', () {
      final layout = VerticalLayout([1.5, 1, 2]);
      expect(layout.offsetOf(2, 100), 250);
      expect(layout.pageAt(0, 100), 0);
      expect(layout.pageAt(149, 100), 0);
      expect(layout.pageAt(150, 100), 1);
      expect(layout.pageAt(10000, 100), 2);
    });

    test('updates report how much a page grew', () {
      final layout = VerticalLayout([1, 1]);
      expect(layout.update(0, 3, 100), 200);
      expect(layout.offsetOf(1, 100), 300);
      expect(layout.update(5, 3, 100), 0);
    });

    test('hints come from engine sizes, clamped', () {
      expect(
        aspectHintFor(
          const ChapterPage(index: 0, url: 'u', width: 800, height: 1200),
        ),
        1.5,
      );
      expect(
        aspectHintFor(const ChapterPage(index: 0, url: 'u')),
        defaultPageAspect,
      );
      expect(
        aspectHintFor(
          const ChapterPage(index: 0, url: 'u', width: 1, height: 100000),
        ),
        40,
      );
    });
  });

  test('only image bytes are accepted', () {
    expect(
      looksLikeImage(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
      isTrue,
    );
    expect(
      looksLikeImage(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D])),
      isTrue,
    );
    expect(
      looksLikeImage(
        Uint8List.fromList([
          ...'RIFF'.codeUnits,
          0,
          0,
          0,
          0,
          ...'WEBP'.codeUnits,
        ]),
      ),
      isTrue,
    );
    expect(looksLikeImage(Uint8List.fromList('<html>'.codeUnits)), isFalse);
    expect(looksLikeImage(Uint8List(0)), isFalse);
  });
}
