import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/core/library/visit_match.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/data/repositories/reading_progress_repository.dart';

import '../helpers.dart';

void main() {
  group('visit matching (D35)', () {
    test('pages compare without fragment, trailing slash or www', () {
      expect(
        comparableUrl('https://www.site.test/manga/abc/#top'),
        comparableUrl('http://site.test/manga/abc'),
      );
      expect(
        comparableUrl('https://site.test/read?id=2'),
        isNot(comparableUrl('https://site.test/read?id=3')),
      );
    });

    test('only pages below the comic address belong to it', () {
      const title = 'https://site.test/manga/solo-leveling/';
      expect(
        isUnderTitle('https://site.test/manga/solo-leveling/ch-3/', title),
        isTrue,
      );
      expect(
        isUnderTitle('https://www.site.test/manga/solo-leveling/ch-3', title),
        isTrue,
      );
      expect(
        isUnderTitle('https://site.test/manga/solo-leveling', title),
        isFalse,
      );
      expect(
        isUnderTitle('https://site.test/manga/solo-leveling-2/ch-1', title),
        isFalse,
      );
      expect(
        isUnderTitle('https://other.test/manga/solo-leveling/ch-3', title),
        isFalse,
      );
      // A comic saved at the site root would own the whole site.
      expect(
        isUnderTitle('https://site.test/a/b', 'https://site.test/'),
        isFalse,
      );
    });

    test('chapter numbers and labels come from the title or address', () {
      expect(chapterNumberIn('Solo Leveling Chapter 27 - Site'), 27);
      expect(chapterNumberIn('/manga/x/chapter-10-5/'), 10);
      expect(chapterNumberIn('/manga/x/ch_12.5'), 12.5);
      expect(chapterNumberIn('Solo Leveling'), isNull);
      expect(chapterLabelFor('https://s.test/x/chapter-4', ''), 'Chapter 4');
      expect(chapterLabelFor('https://s.test/x/prologue', ''), 'prologue');
      expect(chapterLabelFor('https://s.test/x/p', 'Prologue'), 'Prologue');
    });

    test('a comic name is guessed from the page title', () {
      expect(
        comicNameFromPageTitle(
          'Solo Leveling - Read Manga Online Free | MangaSite',
        ),
        'Solo Leveling',
      );
      expect(
        comicNameFromPageTitle('Read Manga Online | Tower of God'),
        'Tower of God',
      );
      expect(comicNameFromPageTitle('Omniscient Reader'), 'Omniscient Reader');
    });
  });

  group('recordVisit', () {
    test('marks listed chapters and pages under the comic as read', () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      final library = LibraryRepository(db);
      final id = await library.add(
        name: 'Solo Leveling',
        host: 'site.test',
        titleUrl: 'https://site.test/manga/solo-leveling/',
      );
      await library.replaceChapters(id, [
        (url: 'https://site.test/read/sl-2', label: 'Chapter 2', number: 2),
        (url: 'https://site.test/read/sl-1', label: 'Chapter 1', number: 1),
      ]);

      // A listed chapter, even outside the comic's address.
      final first = await library.recordVisit(
        url: 'https://www.site.test/read/sl-1/',
      );
      expect(first?.id, id);
      var title = await library.watchById(id).first;
      expect(title!.lastChapterUrl, 'https://site.test/read/sl-1');
      expect(title.lastPageCount, 1);

      // A page under the comic's address that the list did not have.
      await library.recordVisit(
        url: 'https://site.test/manga/solo-leveling/chapter-3/',
        pageTitle: 'Solo Leveling Chapter 3 | Site',
      );
      title = await library.watchById(id).first;
      expect(title!.lastChapterLabel, 'Chapter 3');
      final chapters = await library.watchChapters(id).first;
      expect(chapters.map((c) => c.label), [
        'Chapter 3',
        'Chapter 2',
        'Chapter 1',
      ]);
      // Found by the user, so not an update.
      expect(chapters.first.foundAt, isNull);

      final progress = await ReadingProgressRepository(db)
          .watchHost('site.test')
          .first;
      expect(progress.keys, hasLength(2));
    });

    test('stores nothing for pages outside the library', () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      final library = LibraryRepository(db);
      await library.add(
        name: 'Solo Leveling',
        host: 'site.test',
        titleUrl: 'https://site.test/manga/solo-leveling/',
      );
      for (final url in [
        'https://site.test/manga/solo-leveling/',
        'https://site.test/manga/other-comic/chapter-1',
        'https://elsewhere.test/manga/solo-leveling/chapter-1',
      ]) {
        expect(await library.recordVisit(url: url), isNull);
      }
      final progress = await ReadingProgressRepository(db).watchRecent().first;
      expect(progress, isEmpty);
    });

    test('watchOwner finds the comic of a title or chapter page', () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      final library = LibraryRepository(db);
      final id = await library.add(
        name: 'Solo Leveling',
        host: 'site.test',
        titleUrl: 'https://site.test/manga/solo-leveling',
      );
      await library.replaceChapters(id, [
        (url: 'https://site.test/read/sl-1', label: 'Chapter 1', number: 1),
      ]);
      Future<int?> owner(String url) async =>
          (await library.watchOwner(url).first)?.id;
      expect(await owner('https://site.test/manga/solo-leveling/'), id);
      expect(await owner('https://site.test/manga/solo-leveling/ch-9'), id);
      expect(await owner('https://site.test/read/sl-1#page-3'), id);
      expect(await owner('https://site.test/manga/another'), isNull);
    });
  });

  test('upgrading forgets history and reading outside the library', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final library = LibraryRepository(db);
    final progress = ReadingProgressRepository(db);
    await HistoryRepository(db)
        .recordVisit(url: 'https://any.test/page', title: 'Page');
    await library.add(name: 'Kept', host: 'site.test');
    await progress.save(
      chapterUrl: 'https://site.test/kept/1',
      host: 'site.test',
      pageIndex: 0,
      pageCount: 1,
      titleName: 'Kept',
    );
    await progress.save(
      chapterUrl: 'https://any.test/other/1',
      host: 'any.test',
      pageIndex: 0,
      pageCount: 1,
      titleName: 'Not in library',
    );

    await db.forgetBrowsing();

    expect(await HistoryRepository(db).watch().first, isEmpty);
    final left = await progress.watchRecent().first;
    expect(left.map((row) => row.chapterUrl), ['https://site.test/kept/1']);
  });
}
