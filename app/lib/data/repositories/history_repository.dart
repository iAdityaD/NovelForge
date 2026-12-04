import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'history_repository.g.dart';

/// Visits to the same URL within this window update one entry instead of
/// adding a new row (reloads, redirects, SPA re-renders).
const Duration historyMergeWindow = Duration(minutes: 30);

class HistoryRepository {
  HistoryRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Records a visit, merging with a recent visit to the same URL.
  Future<void> recordVisit({required String url, String title = ''}) async {
    final now = _clock();
    final recent =
        await (_db.select(_db.historyEntries)
              ..where(
                (entry) =>
                    entry.url.equals(url) &
                    entry.visitedAt.isBiggerOrEqualValue(
                      now.subtract(historyMergeWindow),
                    ),
              )
              ..orderBy([(entry) => OrderingTerm.desc(entry.visitedAt)])
              ..limit(1))
            .getSingleOrNull();

    if (recent != null) {
      await (_db.update(
        _db.historyEntries,
      )..where((entry) => entry.id.equals(recent.id))).write(
        HistoryEntriesCompanion(
          visitedAt: Value(now),
          title: title.isEmpty ? const Value.absent() : Value(title),
        ),
      );
      return;
    }
    await _db
        .into(_db.historyEntries)
        .insert(
          HistoryEntriesCompanion.insert(
            url: url,
            title: Value(title),
            visitedAt: now,
          ),
        );
  }

  /// Updates the title of the latest visit to [url] (titles often arrive
  /// after the page has loaded).
  Future<void> updateTitle({required String url, required String title}) async {
    if (title.isEmpty) return;
    final latest =
        await (_db.select(_db.historyEntries)
              ..where((entry) => entry.url.equals(url))
              ..orderBy([(entry) => OrderingTerm.desc(entry.visitedAt)])
              ..limit(1))
            .getSingleOrNull();
    if (latest == null || latest.title == title) return;
    await (_db.update(_db.historyEntries)
          ..where((entry) => entry.id.equals(latest.id)))
        .write(HistoryEntriesCompanion(title: Value(title)));
  }

  /// Newest first, optionally filtered by [query] on URL or title.
  Stream<List<HistoryEntry>> watch({String query = '', int limit = 500}) {
    final select = _db.select(_db.historyEntries)
      ..orderBy([(entry) => OrderingTerm.desc(entry.visitedAt)])
      ..limit(limit);
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final pattern = '%${_escapeLike(trimmed)}%';
      select.where(
        (entry) =>
            entry.url.like(pattern, escapeChar: r'\') |
            entry.title.like(pattern, escapeChar: r'\'),
      );
    }
    return select.watch();
  }

  /// Up to [limit] distinct URLs matching [query], most recent first.
  Future<List<HistoryEntry>> search(String query, {int limit = 8}) async {
    final entries = await watch(query: query, limit: limit * 4).first;
    final seen = <String>{};
    return [
      for (final entry in entries)
        if (seen.add(entry.url)) entry,
    ].take(limit).toList();
  }

  Future<void> delete(int id) => (_db.delete(
    _db.historyEntries,
  )..where((entry) => entry.id.equals(id))).go();

  /// Deletes everything and returns what was deleted, for Undo.
  Future<List<HistoryEntry>> clear() async {
    return _db.transaction(() async {
      final all = await _db.select(_db.historyEntries).get();
      await _db.delete(_db.historyEntries).go();
      return all;
    });
  }

  /// Puts back entries removed by [delete] or [clear].
  Future<void> restore(List<HistoryEntry> entries) async {
    await _db.batch((batch) {
      batch.insertAll(
        _db.historyEntries,
        entries,
        mode: InsertMode.insertOrReplace,
      );
    });
  }
}

String _escapeLike(String value) =>
    value.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

@Riverpod(keepAlive: true)
HistoryRepository historyRepository(Ref ref) =>
    HistoryRepository(ref.watch(appDatabaseProvider));
