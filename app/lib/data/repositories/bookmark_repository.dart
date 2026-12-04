import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'bookmark_repository.g.dart';

class BookmarkRepository {
  BookmarkRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Newest first.
  Stream<List<Bookmark>> watchAll() => (_db.select(
    _db.bookmarks,
  )..orderBy([(bookmark) => OrderingTerm.desc(bookmark.createdAt)])).watch();

  Stream<bool> watchIsBookmarked(String url) =>
      (_db.select(_db.bookmarks)..where((bookmark) => bookmark.url.equals(url)))
          .watchSingleOrNull()
          .map((bookmark) => bookmark != null);

  /// Adds a bookmark, or updates the title if [url] is already bookmarked.
  Future<void> add({required String url, String title = ''}) async {
    await _db
        .into(_db.bookmarks)
        .insert(
          BookmarksCompanion.insert(
            url: url,
            title: Value(title),
            createdAt: _clock(),
          ),
          onConflict: DoUpdate(
            (_) => BookmarksCompanion(title: Value(title)),
            target: [_db.bookmarks.url],
          ),
        );
  }

  /// Removes the bookmark for [url] and returns it, for Undo.
  Future<Bookmark?> remove(String url) async {
    return _db.transaction(() async {
      final existing = await (_db.select(
        _db.bookmarks,
      )..where((bookmark) => bookmark.url.equals(url))).getSingleOrNull();
      if (existing != null) {
        await (_db.delete(
          _db.bookmarks,
        )..where((bookmark) => bookmark.id.equals(existing.id))).go();
      }
      return existing;
    });
  }

  Future<void> restore(Bookmark bookmark) => _db
      .into(_db.bookmarks)
      .insert(bookmark, mode: InsertMode.insertOrReplace);

  /// Up to [limit] bookmarks whose URL or title contains [query].
  Future<List<Bookmark>> search(String query, {int limit = 5}) {
    final pattern = '%${query.trim()}%';
    return (_db.select(_db.bookmarks)
          ..where(
            (bookmark) =>
                bookmark.url.like(pattern) | bookmark.title.like(pattern),
          )
          ..limit(limit))
        .get();
  }
}

@Riverpod(keepAlive: true)
BookmarkRepository bookmarkRepository(Ref ref) =>
    BookmarkRepository(ref.watch(appDatabaseProvider));
