import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/demo/web_samples.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/features/updates/updates_screen.dart';

import '../helpers.dart';

List<LibraryChapterInput> chapters(List<int> numbers) => [
  for (final number in numbers)
    (
      url: 'https://site.test/s/chapter-$number',
      label: 'Chapter $number',
      number: number.toDouble(),
    ),
];

void main() {
  test('chapters found after the first list are updates', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    var now = DateTime(2026, 12, 10, 9);
    final library = LibraryRepository(db, clock: () => now);
    final id = await library.add(name: 'Moon River', host: 'site.test');

    // The first list stored is what the series had: no updates.
    await library.replaceChapters(id, chapters([3, 2, 1]));
    expect(await library.watchUpdates().first, isEmpty);

    now = DateTime(2026, 12, 11, 9);
    await library.replaceChapters(id, chapters([5, 4, 3, 2, 1]));
    var updates = await library.watchUpdates().first;
    expect(
      [for (final u in updates) u.chapter.label],
      ['Chapter 5', 'Chapter 4'],
    );
    expect(updates.first.chapter.foundAt, now);
    expect(updates.every((u) => u.isUnread), isTrue);

    // A later look keeps when each chapter was first found.
    now = DateTime(2026, 12, 12, 9);
    await library.replaceChapters(id, chapters([6, 5, 4, 3, 2, 1]));
    updates = await library.watchUpdates().first;
    expect(updates.first.chapter.label, 'Chapter 6');
    expect(updates[1].chapter.foundAt, DateTime(2026, 12, 11, 9));

    // Titles that do not track updates leave Updates.
    await library.setTrackUpdates(id, false);
    expect(await library.watchUpdates().first, isEmpty);
  });

  test('updates group by day: Today, Yesterday, then days ago', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final now = DateTime(2026, 12, 17, 12);
    await seedWebSamples(db, now: now);
    final library = LibraryRepository(db, clock: () => now);
    final updates = await library.watchUpdates().first;
    expect(updates, isNotEmpty);
    final groups = groupUpdatesByDay(updates, now);
    expect(groups.first.$1, 'Today');
    expect(groups.map((g) => g.$1).toSet().length, groups.length);
  });

  test('samples are added once and never to a library in use', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final library = LibraryRepository(db);
    await library.add(name: 'Mine', host: 'site.test');
    await seedWebSamples(db);
    expect((await library.watchAll().first).map((t) => t.name), ['Mine']);
  });
}
