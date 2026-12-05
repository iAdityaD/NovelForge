import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/recipes/recipe_file.dart';
import 'package:novelforge/data/repositories/recipe_source_repository.dart';

import '../helpers.dart';

const file = '''
{"novelforge_recipes": 1, "name": "Friends' sites",
 "recipes": [
  {"hosts": ["www.Read.test", "mirror.test", "not a host"], "pages": "div.strip", "next": "a.next", "run": "alert(1)"},
  {"hosts": ["list.test"], "chapters": "ul.chapters", "prev": ""},
  {"hosts": ["nothing.test"]},
  {"hosts": [], "pages": "div"},
  "junk"
 ]}
''';

void main() {
  test('reads recipe files and keeps only hosts and selectors', () {
    final parsed = parseRecipeFile(file);
    expect(parsed.name, "Friends' sites");
    expect(parsed.recipes, hasLength(2));
    expect(parsed.recipes.first.hosts, ['read.test', 'mirror.test']);
    expect(parsed.recipes.first.selectors, {
      'pages': 'div.strip',
      'next': 'a.next',
    });
    expect(parsed.recipes.last.selectors, {'chapters': 'ul.chapters'});

    for (final bad in [
      'not json',
      '[]',
      '{"recipes": []}',
      '{"novelforge_recipes": 9, "recipes": []}',
    ]) {
      expect(() => parseRecipeFile(bad), throwsA(isA<RecipeFileException>()));
    }

    final written = writeRecipeFile({
      'read.test': {'pages': 'div.strip'},
    }, name: 'Mine');
    expect(parseRecipeFile(written).recipes.single.hosts, ['read.test']);
  });

  test('GitHub page links download the raw file; only https', () {
    expect(
      recipeSourceUri('https://github.com/me/recipes/blob/main/sets/manga.json')
          .toString(),
      'https://raw.githubusercontent.com/me/recipes/main/sets/manga.json',
    );
    expect(
      recipeSourceUri('https://example.test/r.json#x').toString(),
      'https://example.test/r.json',
    );
    expect(recipeSourceUri('http://example.test/r.json'), isNull);
    expect(recipeSourceUri('javascript:alert(1)'), isNull);
  });

  test('sources give recipes by host and keep the last good copy', () async {
    final database = createTestDatabase();
    addTearDown(database.close);
    var answer = file;
    final requested = <Uri>[];
    final sources = RecipeSourceRepository(
      database,
      download: (url) async {
        requested.add(url);
        if (answer == 'fail') throw const RecipeFileException('No connection');
        return answer;
      },
    );

    expect(
      await sources.add('http://insecure.test/r.json'),
      'Use an https:// address',
    );
    expect(requested, isEmpty);

    expect(
      await sources.add('https://github.com/me/r/blob/main/r.json'),
      isNull,
    );
    expect(requested.single.host, 'raw.githubusercontent.com');
    expect(await sources.recipeFor('https://mirror.test/hero/chapter-1'), {
      'pages': 'div.strip',
      'next': 'a.next',
    });
    expect(await sources.recipeFor('https://other.test/'), isNull);
    expect(
      await sources.add('https://github.com/me/r/blob/main/r.json'),
      'Already added',
    );

    answer = 'fail';
    final url = (await sources.watchAll().first).single.url;
    expect(await sources.update(url), 'No connection');
    final row = (await sources.watchAll().first).single;
    expect(row.error, 'No connection');
    expect(row.recipeCount, 2);
    expect(await sources.recipeFor('https://read.test/x'), isNotNull);

    // A source whose first download fails is not kept.
    expect(await sources.add('https://broken.test/r.json'), 'No connection');
    expect(await sources.watchAll().first, hasLength(1));

    await sources.remove(url);
    expect(await sources.recipeFor('https://read.test/x'), isNull);
  });
}
