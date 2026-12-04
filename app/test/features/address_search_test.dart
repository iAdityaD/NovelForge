import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/bookmark_repository.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/features/browser/screens/address_screen.dart';

import '../helpers.dart';

void main() {
  test('search filters pick history, bookmarks or sites', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final bookmarks = BookmarkRepository(db);
    final history = HistoryRepository(db);
    await history.recordVisit(url: 'https://read.test/ch-1', title: 'Ch 1');
    await history.recordVisit(url: 'https://other.test/', title: 'Other');
    await bookmarks.add(url: 'https://read.test/', title: 'Read');

    Future<List<String>> urls(String query, SearchFilter filter) async => [
      for (final suggestion in await loadAddressSuggestions(
        bookmarks,
        history,
        query,
        filter: filter,
        sites: const [
          (host: 'read.test', url: 'https://read.test/', visits: 3),
          (host: 'other.test', url: 'https://other.test/', visits: 1),
        ],
      ))
        suggestion.url,
    ];

    // All: an empty query shows recent history only.
    expect(await urls('', SearchFilter.all), [
      'https://other.test/',
      'https://read.test/ch-1',
    ]);
    expect(await urls('read', SearchFilter.all), [
      'https://read.test/',
      'https://read.test/ch-1',
    ]);
    expect(await urls('read', SearchFilter.history), [
      'https://read.test/ch-1',
    ]);
    expect(await urls('', SearchFilter.bookmarks), ['https://read.test/']);
    expect(await urls('oth', SearchFilter.sites), ['https://other.test/']);
  });
}
