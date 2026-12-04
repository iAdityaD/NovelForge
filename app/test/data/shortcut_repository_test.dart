import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/shortcut_repository.dart';
import 'package:novelforge/data/repositories/site_icon_repository.dart';

import '../helpers.dart';

void main() {
  test(
    'adds in order, ignores duplicates, reorders and removes with undo',
    () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      final repository = ShortcutRepository(db);

      await repository.add(url: 'https://a.test/', title: 'A');
      await repository.add(url: 'https://b.test/', title: 'B');
      await repository.add(url: 'https://a.test/', title: 'A again');
      var all = await repository.watchAll().first;
      expect(all.map((s) => s.title), ['A', 'B']);

      await repository.reorder([all[1].id, all[0].id]);
      all = await repository.watchAll().first;
      expect(all.map((s) => s.title), ['B', 'A']);

      final removed = await repository.remove(all.first.id);
      expect((await repository.watchAll().first).map((s) => s.title), ['A']);
      await repository.restore(removed!);
      expect((await repository.watchAll().first).map((s) => s.title), [
        'B',
        'A',
      ]);
    },
  );

  test('site icons accept only small PNGs', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SiteIconRepository(db);
    final png = Uint8List.fromList([
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      1,
      2,
    ]);

    expect(await repository.save('a.test', png), isTrue);
    expect(
      await repository.save('b.test', Uint8List.fromList([1, 2, 3])),
      isFalse,
    );
    expect(
      await repository.save(
        'c.test',
        Uint8List(maxSiteIconBytes + 1)..setAll(0, png.sublist(0, 8)),
      ),
      isFalse,
    );
    expect(await repository.save('', png), isFalse);
    expect((await repository.watchAll().first).keys, ['a.test']);
  });
}
