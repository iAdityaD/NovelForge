import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/learned_recipe_repository.dart';

import '../helpers.dart';

void main() {
  const strip = '{"pages":"div.strip"}';
  const reader = '{"pages":"#reader"}';

  test(
    'a recipe is used once two pages agree, and repaired the same way',
    () async {
      final database = createTestDatabase();
      addTearDown(database.close);
      final recipes = LearnedRecipeRepository(database);
      const url = 'https://www.read.test/hero/chapter-1';

      expect(await recipes.observe(url, strip), isFalse);
      expect(await recipes.activeFor(url), isNull);
      expect(
        await recipes.observe('https://read.test/hero/chapter-2', strip),
        isTrue,
      );
      expect(await recipes.activeFor(url), strip);

      // The site changed: one page teaching another recipe is not enough.
      expect(await recipes.observe(url, reader), isFalse);
      expect(await recipes.activeFor(url), strip);
      // A page that still agrees clears the newcomer.
      await recipes.observe(url, strip);
      var row = (await recipes.watchAll().first).single;
      expect(row.candidate, isNull);
      expect(row.confirmations, 3);

      expect(await recipes.observe(url, reader), isFalse);
      expect(await recipes.observe(url, reader), isTrue);
      row = (await recipes.watchAll().first).single;
      expect(row.active, reader);
      expect(row.host, 'read.test');

      await recipes.remove('read.test');
      expect(await recipes.activeFor(url), isNull);
    },
  );

  test('keeps at most maxHosts sites', () async {
    final database = createTestDatabase();
    addTearDown(database.close);
    var clock = DateTime(2026);
    final recipes = LearnedRecipeRepository(
      database,
      now: () => clock = clock.add(const Duration(minutes: 1)),
    );
    for (var i = 0; i <= LearnedRecipeRepository.maxHosts; i++) {
      await recipes.observe('https://site$i.test/c/1', strip);
    }
    final rows = await recipes.watchAll().first;
    expect(rows, hasLength(LearnedRecipeRepository.maxHosts));
    expect(rows.any((row) => row.host == 'site0.test'), isFalse);
  });
}
