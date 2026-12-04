import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import 'browser_settings_repository.dart';

part 'reading_progress_repository.g.dart';

/// Reader positions, for resume and the home page's "Recently read".
class ReadingProgressRepository {
  ReadingProgressRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Records that the reader is on [pageIndex] of [pageCount] in the
  /// chapter at [chapterUrl].
  Future<void> save({
    required String chapterUrl,
    required String host,
    required int pageIndex,
    required int pageCount,
    String titleName = '',
    String chapterLabel = '',
  }) async {
    if (chapterUrl.isEmpty || pageCount <= 0) return;
    await _db
        .into(_db.readingProgress)
        .insertOnConflictUpdate(
          ReadingProgressCompanion.insert(
            chapterUrl: chapterUrl,
            host: host,
            titleName: Value(titleName),
            chapterLabel: Value(chapterLabel),
            pageIndex: pageIndex.clamp(0, pageCount - 1),
            pageCount: pageCount,
            updatedAt: _clock(),
          ),
        );
  }

  /// Records that a chapter of [titleName] was opened in the browser
  /// (without the reader), so the series shows under "Recently read". A
  /// position the reader saved is kept; only the time moves.
  Future<void> recordOpened({
    required String chapterUrl,
    required String host,
    required int pageCount,
    required String titleName,
    String chapterLabel = '',
  }) async {
    if (chapterUrl.isEmpty || pageCount <= 0 || titleName.trim().isEmpty) {
      return;
    }
    await _db.transaction(() async {
      final existing = await find(chapterUrl);
      if (existing != null) {
        await (_db.update(
          _db.readingProgress,
        )..where((row) => row.chapterUrl.equals(chapterUrl))).write(
          ReadingProgressCompanion(
            updatedAt: Value(_clock()),
            titleName: existing.titleName.isEmpty
                ? Value(titleName)
                : const Value.absent(),
          ),
        );
        return;
      }
      await save(
        chapterUrl: chapterUrl,
        host: host,
        pageIndex: 0,
        pageCount: pageCount,
        titleName: titleName,
        chapterLabel: chapterLabel,
      );
    });
  }

  Future<ReadingProgressEntry?> find(String chapterUrl) => (_db.select(
    _db.readingProgress,
  )..where((row) => row.chapterUrl.equals(chapterUrl))).getSingleOrNull();

  /// Latest chapters, newest first, at most one per title (or per site when
  /// the title is unknown), so a binge shows up once.
  Stream<List<ReadingProgressEntry>> watchRecent({int limit = 10}) {
    final select = _db.select(_db.readingProgress)
      ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])
      ..limit(limit * 8);
    return select.watch().map((rows) {
      final seen = <String>{};
      return [
        // Only series: a chapter without a title name says nothing to
        // pick up from.
        for (final row in rows)
          if (row.titleName.trim().isNotEmpty &&
              seen.add('${row.host}|${row.titleName.toLowerCase()}'))
            row,
      ].take(limit).toList();
    });
  }

  /// Progress for every chapter read on [host], by chapter URL.
  Stream<Map<String, ReadingProgressEntry>> watchHost(String host) =>
      (_db.select(_db.readingProgress)..where((row) => row.host.equals(host)))
          .watch()
          .map((rows) => {for (final row in rows) row.chapterUrl: row});

  /// Deletes every entry and returns them, for Undo.
  Future<List<ReadingProgressEntry>> clear() => _db.transaction(() async {
    final all = await _db.select(_db.readingProgress).get();
    await _db.delete(_db.readingProgress).go();
    return all;
  });

  Future<void> restore(List<ReadingProgressEntry> entries) =>
      _db.batch((batch) {
        batch.insertAll(
          _db.readingProgress,
          entries,
          mode: InsertMode.insertOrReplace,
        );
      });
}

@Riverpod(keepAlive: true)
ReadingProgressRepository readingProgressRepository(Ref ref) =>
    ReadingProgressRepository(ref.watch(appDatabaseProvider));

/// "Recently read" for the home page, honouring the user's limit.
// Written by hand like the other Drift-backed streams (DECISIONS.md D10).
final recentlyReadProvider =
    StreamProvider.autoDispose<List<ReadingProgressEntry>>((ref) {
      final limit = ref.watch(recentReadLimitProvider).value ?? 10;
      return ref
          .watch(readingProgressRepositoryProvider)
          .watchRecent(limit: limit);
    });

/// Reading progress on one site, by chapter URL (for chapter states).
final hostProgressProvider = StreamProvider.autoDispose
    .family<Map<String, ReadingProgressEntry>, String>(
      (ref, host) =>
          ref.watch(readingProgressRepositoryProvider).watchHost(host),
    );
