import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'shortcut_repository.g.dart';

/// Home page shortcuts. Only what the user adds: the app ships no site list.
class ShortcutRepository {
  ShortcutRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Stream<List<Shortcut>> watchAll() =>
      (_db.select(_db.shortcuts)..orderBy([
            (shortcut) => OrderingTerm(expression: shortcut.position),
          ]))
          .watch();

  /// Adds [url] at the end. Does nothing if it is already a shortcut.
  Future<void> add({required String url, required String title}) async {
    await _db.transaction(() async {
      final last = await (_db.selectOnly(
        _db.shortcuts,
      )..addColumns([_db.shortcuts.position.max()])).getSingle();
      final position = (last.read(_db.shortcuts.position.max()) ?? -1) + 1;
      await _db
          .into(_db.shortcuts)
          .insert(
            ShortcutsCompanion.insert(
              url: url,
              title: title,
              position: position,
              createdAt: _clock(),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    });
  }

  /// Removes a shortcut and returns it, for Undo.
  Future<Shortcut?> remove(int id) => _db.transaction(() async {
    final existing = await (_db.select(
      _db.shortcuts,
    )..where((shortcut) => shortcut.id.equals(id))).getSingleOrNull();
    if (existing != null) {
      await (_db.delete(
        _db.shortcuts,
      )..where((shortcut) => shortcut.id.equals(id))).go();
    }
    return existing;
  });

  Future<void> restore(Shortcut shortcut) => _db
      .into(_db.shortcuts)
      .insert(shortcut, mode: InsertMode.insertOrReplace);

  /// Saves a new order: [ids] from first to last.
  Future<void> reorder(List<int> ids) => _db.batch((batch) {
    for (var i = 0; i < ids.length; i++) {
      batch.update(
        _db.shortcuts,
        ShortcutsCompanion(position: Value(i)),
        where: (shortcut) => shortcut.id.equals(ids[i]),
      );
    }
  });

  Future<void> rename(int id, String title) =>
      (_db.update(_db.shortcuts)..where((shortcut) => shortcut.id.equals(id)))
          .write(ShortcutsCompanion(title: Value(title)));
}

@Riverpod(keepAlive: true)
ShortcutRepository shortcutRepository(Ref ref) =>
    ShortcutRepository(ref.watch(appDatabaseProvider));

/// Home shortcuts in order.
// Written by hand like the other Drift-backed streams (DECISIONS.md D10).
final shortcutsProvider = StreamProvider<List<Shortcut>>(
  (ref) => ref.watch(shortcutRepositoryProvider).watchAll(),
);
