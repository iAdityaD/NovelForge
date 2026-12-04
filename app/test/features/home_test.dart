import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/core/format/relative_time.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/data/repositories/reading_progress_repository.dart';
import 'package:novelforge/data/repositories/shortcut_repository.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';
import 'package:novelforge/features/browser/state/visited_sites.dart';

import '../helpers.dart';

Future<ProviderContainer> pumpApp(WidgetTester tester) async {
  final container = ProviderContainer(overrides: testOverrides());
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const NovelForgeApp(),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('adds a visited site and a typed site as shortcuts', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    await tester.runAsync(
      () => container
          .read(historyRepositoryProvider)
          .recordVisit(
            url: 'https://read-manga.test/series/1',
            title: 'Series',
          ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add site'));
    await tester.pumpAndSettle();
    expect(find.text('Sites you visit'), findsOneWidget);

    Future<void> letDatabaseFinish() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Read Manga'));
    await letDatabaseFinish();
    await tester.enterText(find.byType(TextField), 'example.org');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Example'));
    await letDatabaseFinish();

    final shortcuts = await tester.runAsync(
      () => container.read(shortcutRepositoryProvider).watchAll().first,
    );
    expect(shortcuts!.map((s) => s.url), [
      'https://read-manga.test/',
      'https://example.org/',
    ]);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read Manga'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      container.read(tabsControllerProvider).activeTab?.url,
      'https://read-manga.test/',
    );
  });

  test('site names and relative times read naturally', () {
    expect(siteNameFromHost('www.read-manga.com'), 'Read Manga');
    expect(siteNameFromHost('m.toons.io'), 'Toons');
    final now = DateTime(2026, 12, 4, 12);
    expect(
      relativeTime(now.subtract(const Duration(seconds: 5)), now),
      'just now',
    );
    expect(
      relativeTime(now.subtract(const Duration(minutes: 5)), now),
      '5m ago',
    );
    expect(relativeTime(now.subtract(const Duration(hours: 2)), now), '2h ago');
    expect(relativeTime(now.subtract(const Duration(days: 3)), now), '3d ago');
    expect(relativeTime(now.subtract(const Duration(days: 15)), now), '2w ago');
  });

  testWidgets('recently read chapters show on the home and open again', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    await tester.runAsync(
      () => container
          .read(readingProgressRepositoryProvider)
          .save(
            chapterUrl: 'https://read.test/hero/chapter-12',
            host: 'read.test',
            pageIndex: 4,
            pageCount: 20,
            titleName: 'Hero Academy',
            chapterLabel: 'Chapter 12',
          ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Recently read'), findsOneWidget);
    expect(find.text('Hero Academy'), findsOneWidget);
    expect(find.textContaining('Chapter 12 · page 5 of 20'), findsOneWidget);

    await tester.tap(find.text('Hero Academy'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container.read(tabsControllerProvider).activeTab!.url,
      'https://read.test/hero/chapter-12',
    );
  });
}
