import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/core/library/library_status.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/data/repositories/reading_progress_repository.dart';

import '../helpers.dart';

ChapterReading reading(
  String url, {
  String title = 'Moon River',
  int page = 3,
}) => (
  host: 'mangasite.test',
  titleName: title,
  chapterUrl: url,
  chapterLabel: 'Chapter ${url.split('-').last}',
  chapterNumber: double.tryParse(url.split('-').last),
  pageIndex: page,
  pageCount: 20,
  nextUrl: null,
  titleUrl: 'https://mangasite.test/series/moon-river/',
);

void main() {
  test('one entry per site and title, however the name is written', () {
    expect(
      libraryTitleKey('www.Site.test', 'Moon  River!'),
      libraryTitleKey('site.test', 'moon river'),
    );
    expect(
      libraryTitleKey('site.test', 'Moon River'),
      isNot(libraryTitleKey('other.test', 'Moon River')),
    );
  });

  test('adds once, records reading only for library titles', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    var now = DateTime(2026, 12, 4);
    final library = LibraryRepository(db, clock: () => now);

    await library.recordReading(reading('https://mangasite.test/ch-1'));
    expect(await library.search(''), isEmpty);

    final id = await library.add(
      name: 'Moon River',
      host: 'mangasite.test',
      status: LibraryStatus.plan,
    );
    expect(
      await library.add(
        name: 'moon river',
        host: 'mangasite.test',
        coverUrl: 'https://cdn.test/moon.jpg',
      ),
      id,
    );

    now = now.add(const Duration(hours: 1));
    await library.recordReading(reading('https://mangasite.test/ch-4'));
    final title = (await library.watchById(id).first)!;
    expect(title.lastChapterLabel, 'Chapter 4');
    expect(title.lastPageIndex, 3);
    expect(title.titleUrl, 'https://mangasite.test/series/moon-river/');
    expect(title.coverUrl, 'https://cdn.test/moon.jpg');
    // Reading a planned title moves it to Reading.
    expect(title.status, LibraryStatus.reading.wireName);
    expect(
      await library.watchByStatus(LibraryStatus.reading).first,
      hasLength(1),
    );

    await library.setStatus(id, LibraryStatus.paused);
    expect(await library.watchByStatus(LibraryStatus.reading).first, isEmpty);
    expect(await library.search('river'), hasLength(1));
  });

  test('series pages refresh only titles in the library', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final library = LibraryRepository(db);
    const chapters = <LibraryChapterInput>[
      (url: 'https://mangasite.test/ch-2', label: 'Chapter 2', number: 2),
      (url: 'https://mangasite.test/ch-1', label: 'Chapter 1', number: 1),
    ];

    await library.updateFromTitlePage(
      host: 'mangasite.test',
      name: 'Moon River',
      pageUrl: 'https://mangasite.test/series/moon-river/',
      chapters: chapters,
    );
    expect(await library.search(''), isEmpty);

    final id = await library.add(name: 'Moon River', host: 'mangasite.test');
    await library.updateFromTitlePage(
      host: 'mangasite.test',
      name: 'Moon River',
      pageUrl: 'https://mangasite.test/series/moon-river/',
      chapters: chapters,
      coverUrl: 'https://cdn.test/moon.webp',
    );
    final stored = await library.watchChapters(id).first;
    expect(stored.map((chapter) => chapter.label), ['Chapter 2', 'Chapter 1']);
    final title = (await library.watchById(id).first)!;
    expect(title.coverUrl, 'https://cdn.test/moon.webp');
    expect(title.coverReferer, 'https://mangasite.test/series/moon-river/');

    final removed = await library.remove(id);
    expect(await library.search(''), isEmpty);
    expect(await library.watchChapters(id).first, isEmpty);
    await library.restore(removed!);
    expect(await library.watchChapters(id).first, hasLength(2));
  });

  test('a title added after reading starts at the last chapter read', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    await ReadingProgressRepository(db).save(
      chapterUrl: 'https://www.mangasite.test/ch-7',
      host: 'www.mangasite.test',
      titleName: 'Moon River',
      chapterLabel: 'Chapter 7',
      pageIndex: 4,
      pageCount: 30,
    );
    final library = LibraryRepository(db);
    final id = await library.add(
      name: 'Moon River',
      host: 'mangasite.test',
      status: LibraryStatus.plan,
    );
    final title = (await library.watchById(id).first)!;
    expect(title.lastChapterUrl, 'https://www.mangasite.test/ch-7');
    expect(title.lastChapterLabel, 'Chapter 7');
    expect(title.lastPageIndex, 4);
    expect(title.status, LibraryStatus.reading.wireName);
  });
}
