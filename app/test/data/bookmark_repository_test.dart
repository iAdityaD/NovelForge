import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/repositories/bookmark_repository.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late BookmarkRepository repository;

  setUp(() {
    db = createTestDatabase();
    repository = BookmarkRepository(db);
  });

  tearDown(() => db.close());

  test('add is idempotent per URL and updates the title', () async {
    await repository.add(url: 'https://a.test/', title: 'Old');
    await repository.add(url: 'https://a.test/', title: 'New');
    final all = await repository.watchAll().first;
    expect(all, hasLength(1));
    expect(all.single.title, 'New');
  });

  test('watchIsBookmarked follows add and remove', () async {
    expect(
      await repository.watchIsBookmarked('https://a.test/').first,
      isFalse,
    );
    await repository.add(url: 'https://a.test/');
    expect(await repository.watchIsBookmarked('https://a.test/').first, isTrue);
    final removed = await repository.remove('https://a.test/');
    expect(removed?.url, 'https://a.test/');
    expect(
      await repository.watchIsBookmarked('https://a.test/').first,
      isFalse,
    );
    await repository.restore(removed!);
    expect(await repository.watchIsBookmarked('https://a.test/').first, isTrue);
  });

  test('remove of an unknown URL returns null', () async {
    expect(await repository.remove('https://nope.test/'), isNull);
  });
}
