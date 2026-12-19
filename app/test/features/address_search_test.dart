import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/bookmark_repository.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/features/browser/screens/address_screen.dart';

import '../helpers.dart';

void main() {
  test('search suggests only what the user saved (D35)', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final bookmarks = BookmarkRepository(db);
    final library = LibraryRepository(db);
    await bookmarks.add(url: 'https://read.test/', title: 'Read');
    await library.add(
      name: 'Readable Comic',
      host: 'comics.test',
      titleUrl: 'https://comics.test/comic/readable',
    );

    Future<List<String>> urls(String query, SearchFilter filter) async => [
      for (final suggestion in await loadAddressSuggestions(
        bookmarks,
        query,
        filter: filter,
        library: library,
      ))
        suggestion.url,
    ];

    // All: an empty query suggests nothing (there is no history).
    expect(await urls('', SearchFilter.all), isEmpty);
    expect(await urls('read', SearchFilter.all), [
      'https://read.test/',
      'https://comics.test/comic/readable',
    ]);
    expect(await urls('', SearchFilter.bookmarks), ['https://read.test/']);
    expect(await urls('read', SearchFilter.library), [
      'https://comics.test/comic/readable',
    ]);
    expect(SearchFilter.values.map((filter) => filter.label), [
      'All',
      'Bookmarks',
      'Library',
    ]);
  });
}
