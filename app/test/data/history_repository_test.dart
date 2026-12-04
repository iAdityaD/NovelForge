import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/repositories/history_repository.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late DateTime now;
  late HistoryRepository repository;

  setUp(() {
    db = createTestDatabase();
    now = DateTime(2026, 12, 4, 12);
    repository = HistoryRepository(db, clock: () => now);
  });

  tearDown(() => db.close());

  test('merges repeat visits inside the merge window', () async {
    await repository.recordVisit(url: 'https://a.test/1', title: 'One');
    now = now.add(const Duration(minutes: 5));
    await repository.recordVisit(url: 'https://a.test/1');

    final entries = await repository.watch().first;
    expect(entries, hasLength(1));
    expect(entries.single.title, 'One');
    expect(entries.single.visitedAt, now);
  });

  test('adds a new entry after the merge window', () async {
    await repository.recordVisit(url: 'https://a.test/1');
    now = now.add(historyMergeWindow + const Duration(minutes: 1));
    await repository.recordVisit(url: 'https://a.test/1');
    expect(await repository.watch().first, hasLength(2));
  });

  test('updateTitle fills in a late title', () async {
    await repository.recordVisit(url: 'https://a.test/1');
    await repository.updateTitle(url: 'https://a.test/1', title: 'Chapter 1');
    expect((await repository.watch().first).single.title, 'Chapter 1');
  });

  test('filters by title or URL and escapes LIKE wildcards', () async {
    await repository.recordVisit(url: 'https://a.test/ch_1', title: 'Solo');
    await repository.recordVisit(
      url: 'https://b.test/ch-2',
      title: '100% Hero',
    );

    expect(
      (await repository.watch(query: 'solo').first).single.url,
      'https://a.test/ch_1',
    );
    expect(await repository.watch(query: 'b.test').first, hasLength(1));
    expect(
      (await repository.watch(query: '100%').first).single.title,
      '100% Hero',
    );
    expect(await repository.watch(query: 'ch_').first, hasLength(1));
  });

  test('search returns distinct URLs', () async {
    await repository.recordVisit(url: 'https://a.test/1');
    now = now.add(const Duration(hours: 2));
    await repository.recordVisit(url: 'https://a.test/1');
    await repository.recordVisit(url: 'https://a.test/2');
    final results = await repository.search('a.test');
    expect(results.map((entry) => entry.url), [
      'https://a.test/2',
      'https://a.test/1',
    ]);
  });

  test('clear and restore round-trips', () async {
    await repository.recordVisit(url: 'https://a.test/1');
    await repository.recordVisit(url: 'https://a.test/2');
    final removed = await repository.clear();
    expect(await repository.watch().first, isEmpty);
    await repository.restore(removed);
    expect(await repository.watch().first, hasLength(2));
  });

  test('delete removes one entry', () async {
    await repository.recordVisit(url: 'https://a.test/1');
    final entry = (await repository.watch().first).single;
    await repository.delete(entry.id);
    expect(await repository.watch().first, isEmpty);
  });
}
