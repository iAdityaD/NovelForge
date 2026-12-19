import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/engine_host/full_chapter_list.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../../helpers.dart';

const _series = 'https://read.test/series/moon-river';

TitleChapterLink _chapter(int number) => TitleChapterLink(
  url: '$_series/chapter-$number',
  label: 'Chapter $number',
  number: number.toDouble(),
);

PageAnalysis _listPage(
  String url,
  List<int> numbers, {
  List<String>? more,
  ChapterPager? pager,
}) => PageAnalysis(
  url: url,
  seq: 1,
  kind: PageKind.titleDetails,
  confidence: const {PageKind.titleDetails: 0.9},
  title: TitleInfo(
    name: 'Moon River',
    chapters: [for (final number in numbers) _chapter(number)],
    listPages: more ?? const [],
    pager: pager,
  ),
);

void main() {
  test('merging list pages keeps each chapter once, newest first', () {
    final merged = mergeChapterInputs([
      [(url: 'c4', label: '4', number: 4), (url: 'c3', label: '3', number: 3)],
      [
        (url: 'c3', label: '3', number: 3),
        (url: 'extra', label: 'Extra', number: null),
        (url: 'c5', label: '5', number: 5),
        (url: 'c1', label: '1', number: 1),
      ],
    ]);
    expect(merged.map((chapter) => chapter.url), [
      'c5',
      'c4',
      'c3',
      'c1',
      'extra',
    ]);
  });

  test('reads every list page; a page that fails is reported', () async {
    final analyzer = FakePageAnalyzer({
      '$_series?page=2': _listPage('$_series?page=2', [4, 3]),
    });
    final full = await fullChapterList(
      _listPage(
        _series,
        [6, 5],
        more: ['$_series?page=2', '$_series?page=3'],
      ).title!,
      analyzer,
      pageUrl: _series,
    );
    expect(analyzer.requested, ['$_series?page=2', '$_series?page=3']);
    expect(full.chapters.map((chapter) => chapter.number), [6, 5, 4, 3]);
    expect(full.complete, isFalse);
  });

  test(
    'a list behind page buttons is pressed through off screen (v6)',
    () async {
      final analyzer = FakePageAnalyzer(const {}, {
        _series: (
          chapters: [for (var n = 9; n >= 1; n--) _chapter(n)],
          complete: true,
        ),
      });
      final full = await fullChapterList(
        _listPage(_series, [
          6,
          5,
          4,
        ], pager: const ChapterPager(count: 3, current: 2)).title!,
        analyzer,
        pageUrl: _series,
      );
      expect(analyzer.requested, ['collect $_series']);
      expect(full.chapters.map((chapter) => chapter.number), [
        9,
        8,
        7,
        6,
        5,
        4,
        3,
        2,
        1,
      ]);
      expect(full.complete, isTrue);

      final failed = await fullChapterList(
        _listPage(_series, [
          6,
          5,
        ], pager: const ChapterPager(count: 3, current: 2)).title!,
        FakePageAnalyzer(),
        pageUrl: _series,
      );
      expect(failed.chapters.map((chapter) => chapter.number), [6, 5]);
      expect(failed.complete, isFalse);
    },
  );

  test('keepMissing keeps chapters a failed page would have dropped', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final library = LibraryRepository(db);
    final id = await library.add(name: 'Moon River', host: 'read.test');
    await library.replaceChapters(id, [
      (url: 'c2', label: '2', number: 2),
      (url: 'c1', label: '1', number: 1),
    ]);
    await library.replaceChapters(id, [
      (url: 'c3', label: '3', number: 3),
    ], keepMissing: true);
    final stored = await library.watchChapters(id).first;
    expect(stored.map((chapter) => chapter.url), ['c3', 'c2', 'c1']);
  });

  testWidgets('adding a series with a paged chapter list stores every page', (
    tester,
  ) async {
    final analyzer = FakePageAnalyzer({
      '$_series?page=2': _listPage('$_series?page=2', [3, 2]),
      '$_series?page=3': _listPage('$_series?page=3', [1]),
    });
    final container = ProviderContainer(
      overrides: testOverrides(pageAnalyzer: analyzer),
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    // The app opens on Library; start in Browse.
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();

    Future<void> letDatabaseFinish() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTabId!;
    tabs
      ..navigate(id, _series)
      ..onLoadStopped(id);
    container.read(engineResultsProvider.notifier)
      ..onMessage(id, const EngineReady(engineVersion: '0.1.0', url: _series))
      ..onMessage(
        id,
        PageAnalyzed(
          _listPage(
            _series,
            [5, 4],
            more: ['$_series?page=2', '$_series?page=3'],
          ),
        ),
      );
    await letDatabaseFinish();

    await tester.tap(find.byTooltip('Add to library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await letDatabaseFinish();
    await tester.tap(find.text('Add to Reading'));
    await letDatabaseFinish();
    final library = container.read(libraryRepositoryProvider);
    final entry = await tester.runAsync(
      () => library.watchTitle('read.test', 'Moon River').first,
    );
    final chapters = await tester.runAsync(
      () => library.watchChapters(entry!.id).first,
    );
    expect(chapters!.map((chapter) => chapter.number), [5, 4, 3, 2, 1]);
    expect(analyzer.requested, ['$_series?page=2', '$_series?page=3']);

    await tester.pumpWidget(const SizedBox.shrink());
    await letDatabaseFinish();
  });
}
