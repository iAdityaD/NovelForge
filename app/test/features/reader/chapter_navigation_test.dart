import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/core/navigation/open_url_request.dart';
import 'package:novelforge/core/navigation/reader_request.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/reader/reader_screen.dart';
import 'package:novelforge/features/reader/state/chapter_neighbours.dart';
import 'package:novelforge/features/reader/state/chapter_parts.dart';

import '../../helpers.dart';
import 'reader_logic_test.dart' show chapterAt;
import 'reader_screen_test.dart' show tinyPng;

List<ChapterPage> _pages(String prefix, int count) => [
  for (var i = 0; i < count; i++)
    ChapterPage(index: i, url: '$prefix/$i.jpg', width: 800, height: 1200),
];

PageAnalysis _withExtraction(
  String url,
  ChapterExtraction Function(ChapterExtraction) change,
) {
  final base = chapterAt(url);
  return base.copyWith(extraction: change(base.extraction!));
}

Future<ProviderContainer> _openReader(
  WidgetTester tester,
  PageAnalysis analysis, {
  FakePageAnalyzer? analyzer,
  Future<void> Function(ProviderContainer)? seed,
}) async {
  final container = ProviderContainer(
    overrides: testOverrides(
      fetcher: (url, {required referer, userAgent}) async => tinyPng,
      pageAnalyzer: analyzer,
    ),
  );
  addTearDown(container.dispose);
  if (seed != null) await tester.runAsync(() => seed(container));
  container.read(engineResultsProvider.notifier)
    ..onMessage('t', EngineReady(engineVersion: '1', url: analysis.url))
    ..onMessage('t', PageAnalyzed(analysis));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: ReaderScreen(
          request: ReaderRequest(tabId: 't', isPrivate: false),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pump();
  return container;
}

Future<void> _showControls(WidgetTester tester) async {
  await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _closeReader(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
}

void main() {
  group('neighbourChapters', () {
    const list = <ListedChapter>[
      (url: 'c3', number: 3),
      (url: 'c2.5', number: 2.5),
      (url: 'c2', number: 2),
      (url: 'extra', number: null),
      (url: 'c1', number: 1),
    ];

    test('finds the nearest numbers on both sides', () {
      final result = neighbourChapters(
        list,
        currentUrl: 'c2',
        currentNumber: 2,
      );
      expect(result.next, 'c2.5');
      expect(result.prev, 'c1');
    });

    test('uses the listed number when the page has none', () {
      final result = neighbourChapters(
        list,
        currentUrl: 'c3',
        currentNumber: null,
      );
      expect(result.next, isNull);
      expect(result.prev, 'c2.5');
    });

    test('nothing without a number', () {
      final result = neighbourChapters(
        list,
        currentUrl: 'unknown',
        currentNumber: null,
      );
      expect(result.next, isNull);
      expect(result.prev, isNull);
    });
  });

  group('ChapterPartPages', () {
    test('loads later parts first and keeps the order', () {
      final parts = ChapterPartPages(
        parts: const ChapterParts(current: 2, urls: ['p1', 'p2', 'p3']),
        currentPages: _pages('p2', 2),
      );
      expect(parts.loadOrder, [3, 1]);
      expect(parts.add(3, _pages('p3', 3)), 0);
      expect(parts.pages.map((page) => page.url), [
        'p2/0.jpg',
        'p2/1.jpg',
        'p3/0.jpg',
        'p3/1.jpg',
        'p3/2.jpg',
      ]);
      // Part 1 lands before the page being read: the view must move by 4.
      expect(parts.add(1, _pages('p1', 4)), 4);
      expect(parts.pages.first.url, 'p1/0.jpg');
      expect(parts.pages.last.index, 8);
      expect(parts.isComplete, isTrue);
      expect(parts.failedCount, 0);
    });

    test('a part with no pages counts as failed, never as the end', () {
      final parts = ChapterPartPages(
        parts: const ChapterParts(current: 1, urls: ['p1', 'p2', 'p3']),
        currentPages: _pages('p1', 2),
      );
      parts
        ..add(2, const [])
        ..add(3, _pages('p3', 1));
      expect(parts.failedCount, 1);
      expect(parts.isComplete, isTrue);
      expect(parts.pages, hasLength(3));
    });
  });

  testWidgets('a chapter split over pages reads as one', (tester) async {
    const base = 'https://read.test/ch-12';
    final analyzer = FakePageAnalyzer({
      '$base?page=2': chapterAt('$base?page=2', pages: 2),
      '$base?page=3': chapterAt('$base?page=3', pages: 4),
    });
    await _openReader(
      tester,
      _withExtraction(
        base,
        (extraction) => extraction.copyWith(
          parts: const ChapterParts(
            current: 1,
            urls: [base, '$base?page=2', '$base?page=3'],
          ),
        ),
      ),
      analyzer: analyzer,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(analyzer.requested, ['$base?page=2', '$base?page=3']);
    await _showControls(tester);
    expect(find.text('1 / 9'), findsOneWidget);
    await _closeReader(tester);
  });

  testWidgets('next presses the site button when there is no link', (
    tester,
  ) async {
    const ch12 = 'https://read.test/ch-12';
    const ch13 = 'https://read.test/ch-13';
    final container = await _openReader(
      tester,
      _withExtraction(
        ch12,
        (extraction) => extraction.copyWith(nextClick: true),
      ),
    );
    await _showControls(tester);
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pump();
    expect(find.text('Loading chapter…'), findsOneWidget);
    expect(container.read(openUrlRequestsProvider), isNull);

    container.read(engineResultsProvider.notifier)
      ..onNavigationStarted('t', ch13)
      ..onMessage('t', const EngineReady(engineVersion: '1', url: ch13))
      ..onMessage('t', PageAnalyzed(chapterAt(ch13, pages: 5)));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Loading chapter…'), findsNothing);
    expect(find.text('1 / 5'), findsOneWidget);
    await _closeReader(tester);
  });

  testWidgets('next falls back to the library chapter list', (tester) async {
    const ch12 = 'https://read.test/ch-12';
    const ch13 = 'https://read.test/ch-13';
    final container = await _openReader(
      tester,
      chapterAt(ch12),
      seed: (container) async {
        final library = container.read(libraryRepositoryProvider);
        final id = await library.add(name: 'Title', host: 'read.test');
        await library.replaceChapters(id, [
          (url: ch13, label: 'Chapter 13', number: 13),
          (url: ch12, label: 'Chapter 12', number: 12),
        ]);
      },
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await _showControls(tester);
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pump();
    expect(container.read(openUrlRequestsProvider)?.url, ch13);
    await _closeReader(tester);
  });
}
