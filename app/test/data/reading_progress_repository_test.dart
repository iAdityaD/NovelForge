import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/browser_settings_repository.dart';
import 'package:novelforge/data/repositories/reading_progress_repository.dart';

import '../helpers.dart';

void main() {
  test(
    'saves, resumes and lists one chapter per title, newest first',
    () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      var now = DateTime(2026, 12, 4, 10);
      final repository = ReadingProgressRepository(db, clock: () => now);

      Future<void> read(String url, String title, int page) async {
        now = now.add(const Duration(minutes: 5));
        await repository.save(
          chapterUrl: url,
          host: 'read.test',
          pageIndex: page,
          pageCount: 20,
          titleName: title,
          chapterLabel: url.split('/').last,
        );
      }

      await read('https://read.test/a/ch-1', 'A', 19);
      await read('https://read.test/a/ch-2', 'A', 4);
      await read('https://read.test/b/ch-9', 'B', 99);

      expect((await repository.find('https://read.test/a/ch-2'))?.pageIndex, 4);
      // Clamped to the last page.
      expect(
        (await repository.find('https://read.test/b/ch-9'))?.pageIndex,
        19,
      );

      final recent = await repository.watchRecent().first;
      expect(recent.map((entry) => entry.chapterUrl), [
        'https://read.test/b/ch-9',
        'https://read.test/a/ch-2',
      ]);
      expect(await repository.watchRecent(limit: 1).first, hasLength(1));

      final cleared = await repository.clear();
      expect(await repository.watchRecent().first, isEmpty);
      await repository.restore(cleared);
      expect(await repository.watchRecent().first, hasLength(2));
    },
  );

  test(
    'only series count as recently read; opening keeps the position',
    () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      var now = DateTime(2026, 12, 4, 10);
      final repository = ReadingProgressRepository(db, clock: () => now);
      await repository.save(
        chapterUrl: 'https://read.test/page',
        host: 'read.test',
        pageIndex: 0,
        pageCount: 3,
      );
      await repository.save(
        chapterUrl: 'https://read.test/a/ch-1',
        host: 'read.test',
        pageIndex: 7,
        pageCount: 20,
        titleName: 'A',
      );
      now = now.add(const Duration(minutes: 5));
      await repository.recordOpened(
        chapterUrl: 'https://other.test/b/ch-3',
        host: 'other.test',
        pageCount: 12,
        titleName: 'B',
        chapterLabel: 'Chapter 3',
      );
      now = now.add(const Duration(minutes: 5));
      await repository.recordOpened(
        chapterUrl: 'https://read.test/a/ch-1',
        host: 'read.test',
        pageCount: 20,
        titleName: 'A',
      );
      final recent = await repository.watchRecent().first;
      expect(recent.map((entry) => entry.titleName), ['A', 'B']);
      expect(recent.first.pageIndex, 7);
      expect(recent.last.pageIndex, 0);
    },
  );

  test('reading mode per site keeps the auto reader override', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final settings = BrowserSettingsRepository(db);

    expect(await settings.siteReadingMode('read.test'), isNull);
    await settings.setSiteAutoReader('read.test', enabled: false);
    await settings.setSiteReadingMode('read.test', 'paged_rtl');
    expect(await settings.siteReadingMode('read.test'), 'paged_rtl');
    expect(await settings.watchSiteAutoReader('read.test').first, isFalse);

    await settings.setSiteAutoReader('read.test', enabled: null);
    expect(await settings.siteReadingMode('read.test'), 'paged_rtl');
    expect(await settings.watchRecentReadLimit().first, 10);
    await settings.setRecentReadLimit(20);
    expect(await settings.watchRecentReadLimit().first, 20);
  });
}
