import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/engine_host/full_chapter_list.dart';
import 'package:novelforge/engine_host/library_update_checker.dart';

import '../helpers.dart';

List<LibraryChapterInput> chapters(String slug, List<int> numbers) => [
  for (final number in numbers)
    (
      url: 'https://site.test/$slug/chapter-$number',
      label: 'Chapter $number',
      number: number.toDouble(),
    ),
];

void main() {
  test('a check stores new chapters as updates and counts them', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    var now = DateTime(2026, 12, 10);
    final library = LibraryRepository(db, clock: () => now);
    final moon = await library.add(name: 'Moon', host: 'site.test');
    final star = await library.add(name: 'Star', host: 'site.test');
    await library.replaceChapters(
      moon,
      chapters('moon', [2, 1]),
      titleUrl: 'https://site.test/moon',
    );
    await library.replaceChapters(
      star,
      chapters('star', [1]),
      titleUrl: 'https://site.test/star',
    );

    now = DateTime(2026, 12, 11);
    final progress = <String>[];
    final titles = titlesToCheck(
      await library.watchAll().first,
      skipFinished: true,
    );
    final result = await checkLibrary(
      titles,
      library: library,
      read: (title) async => title.name == 'Moon'
          ? (chapters: chapters('moon', [4, 3, 2, 1]), complete: true)
          : null,
      onProgress: (done, title) => progress.add('$done ${title.name}'),
      cancelled: () => false,
      clock: () => now,
    );

    expect(progress, ['0 Moon', '1 Star']);
    expect(result.checked, 2);
    expect(result.newChapters, 2);
    expect(result.failed, ['Star']);
    final updates = await library.watchUpdates().first;
    expect(
      [for (final u in updates) u.chapter.label],
      ['Chapter 4', 'Chapter 3'],
    );
  });

  test('only tracked titles with a series page, finished ones optional', () {
    LibraryTitle title(String name, String status, {bool track = true}) =>
        LibraryTitle(
          id: name.hashCode,
          titleKey: name,
          name: name,
          host: 'site.test',
          titleUrl: name == 'NoPage' ? null : 'https://site.test/$name',
          status: status,
          addedAt: DateTime(2026),
          updatedAt: DateTime(2026),
          lastChapterLabel: '',
          lastPageIndex: 0,
          lastPageCount: 0,
          tags: '',
          trackUpdates: track,
        );
    final titles = [
      title('Reading', 'reading'),
      title('Done', 'completed'),
      title('Off', 'reading', track: false),
      title('NoPage', 'reading'),
    ];
    expect(titlesToCheck(titles, skipFinished: true).map((t) => t.name), [
      'Reading',
    ]);
    expect(titlesToCheck(titles, skipFinished: false).map((t) => t.name), [
      'Reading',
      'Done',
    ]);
  });

  test('a check stops when cancelled', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final library = LibraryRepository(db);
    await library.add(name: 'A', host: 'site.test');
    await library.add(name: 'B', host: 'site.test');
    var cancel = false;
    final result = await checkLibrary(
      await library.watchAll().first,
      library: library,
      read: (title) async {
        cancel = true;
        return null as FullChapterList?;
      },
      onProgress: (_, _) {},
      cancelled: () => cancel,
    );
    expect(result.checked, 1);
    expect(result.cancelled, isTrue);
  });

  test('automatic checks are due after the interval', () {
    final now = DateTime(2026, 12, 17, 12);
    expect(updateCheckDue(null, 12, now), isTrue);
    expect(
      updateCheckDue(now.subtract(const Duration(hours: 11)), 12, now),
      isFalse,
    );
    expect(
      updateCheckDue(now.subtract(const Duration(hours: 12)), 12, now),
      isTrue,
    );
  });
}
