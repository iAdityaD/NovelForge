import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/library/library_status.dart';
import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'library_repository.g.dart';

/// A chapter link from a series page, as the library stores it.
typedef LibraryChapterInput = ({String url, String label, double? number});

/// Chapters of several list pages as one list: each URL once, numbered
/// chapters newest first, unnumbered ones after them in page order.
List<LibraryChapterInput> mergeChapterInputs(
  List<List<LibraryChapterInput>> lists,
) {
  final seen = <String>{};
  final numbered = <(LibraryChapterInput, int)>[];
  final unnumbered = <LibraryChapterInput>[];
  for (final list in lists) {
    for (final chapter in list) {
      if (!seen.add(chapter.url)) continue;
      if (chapter.number == null) {
        unnumbered.add(chapter);
      } else {
        numbered.add((chapter, numbered.length));
      }
    }
  }
  // List.sort is not stable: ties keep their order through the position.
  numbered.sort((a, b) {
    final byNumber = b.$1.number!.compareTo(a.$1.number!);
    return byNumber != 0 ? byNumber : a.$2.compareTo(b.$2);
  });
  return [for (final (chapter, _) in numbered) chapter, ...unnumbered];
}

/// What the reader knows about the chapter being read.
typedef ChapterReading = ({
  String host,
  String titleName,
  String chapterUrl,
  String chapterLabel,
  double? chapterNumber,
  int pageIndex,
  int pageCount,
  String? nextUrl,
  String? titleUrl,
});

/// The user's library (M4.5): titles, their status and last chapter, and
/// the chapter lists seen on their series pages.
class LibraryRepository {
  LibraryRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Adds a title, or returns the existing one with the same key. Fields
  /// given here fill in what the existing entry does not know yet.
  Future<int> add({
    required String name,
    required String host,
    String? titleUrl,
    String? coverUrl,
    String? coverReferer,
    LibraryStatus status = LibraryStatus.reading,
  }) async {
    final key = libraryTitleKey(host, name);
    return _db.transaction(() async {
      final existing = await _byKey(key);
      if (existing != null) {
        await (_db.update(
          _db.libraryTitles,
        )..where((row) => row.id.equals(existing.id))).write(
          LibraryTitlesCompanion(
            titleUrl: existing.titleUrl == null && titleUrl != null
                ? Value(titleUrl)
                : const Value.absent(),
            coverUrl: existing.coverUrl == null && coverUrl != null
                ? Value(coverUrl)
                : const Value.absent(),
            coverReferer: existing.coverUrl == null && coverUrl != null
                ? Value(coverReferer)
                : const Value.absent(),
          ),
        );
        return existing.id;
      }
      final now = _clock();
      // Reading done before the title was added still counts.
      final read = await _latestProgress(key);
      return _db
          .into(_db.libraryTitles)
          .insert(
            LibraryTitlesCompanion.insert(
              titleKey: key,
              name: name,
              host: host,
              titleUrl: Value(titleUrl),
              coverUrl: Value(coverUrl),
              coverReferer: Value(coverReferer),
              status: Value(
                (read != null && status == LibraryStatus.plan
                        ? LibraryStatus.reading
                        : status)
                    .wireName,
              ),
              addedAt: now,
              updatedAt: now,
              lastChapterUrl: Value(read?.chapterUrl),
              lastChapterLabel: Value(read?.chapterLabel ?? ''),
              lastReadAt: Value(read?.updatedAt),
              lastPageIndex: Value(read?.pageIndex ?? 0),
              lastPageCount: Value(read?.pageCount ?? 0),
            ),
          );
    });
  }

  /// The most recent reading progress saved for the title with [key].
  Future<ReadingProgressEntry?> _latestProgress(String key) async {
    final host = key.substring(0, key.indexOf('|'));
    final rows =
        await (_db.select(_db.readingProgress)
              ..where(
                (row) => row.host.equals(host) | row.host.equals('www.$host'),
              )
              ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)]))
            .get();
    for (final row in rows) {
      if (libraryTitleKey(row.host, row.titleName) == key) return row;
    }
    return null;
  }

  Future<LibraryTitle?> _byKey(String key) => (_db.select(
    _db.libraryTitles,
  )..where((row) => row.titleKey.equals(key))).getSingleOrNull();

  /// The library entry for [name] on [host], live.
  Stream<LibraryTitle?> watchTitle(String host, String name) =>
      (_db.select(_db.libraryTitles)
            ..where((row) => row.titleKey.equals(libraryTitleKey(host, name))))
          .watchSingleOrNull();

  Stream<LibraryTitle?> watchById(int id) => (_db.select(
    _db.libraryTitles,
  )..where((row) => row.id.equals(id))).watchSingleOrNull();

  /// Titles with [status], most recently read first, then newest added.
  Stream<List<LibraryTitle>> watchByStatus(LibraryStatus status) =>
      (_db.select(_db.libraryTitles)
            ..where((row) => row.status.equals(status.wireName))
            ..orderBy([
              (row) => OrderingTerm(
                expression: row.lastReadAt,
                mode: OrderingMode.desc,
                nulls: NullsOrder.last,
              ),
              (row) => OrderingTerm.desc(row.addedAt),
            ]))
          .watch();

  /// Titles whose name contains [query], for search.
  Future<List<LibraryTitle>> search(String query, {int limit = 40}) {
    final trimmed = query.trim();
    final select = _db.select(_db.libraryTitles)
      ..orderBy([(row) => OrderingTerm.asc(row.name)])
      ..limit(limit);
    if (trimmed.isNotEmpty) {
      select.where((row) => row.name.like('%$trimmed%'));
    }
    return select.get();
  }

  Future<void> setStatus(int id, LibraryStatus status) =>
      (_db.update(_db.libraryTitles)..where((row) => row.id.equals(id))).write(
        LibraryTitlesCompanion(
          status: Value(status.wireName),
          updatedAt: Value(_clock()),
        ),
      );

  /// Removes a title and returns it with its chapters, for Undo.
  Future<(LibraryTitle, List<LibraryChapter>)?> remove(int id) =>
      _db.transaction(() async {
        final title = await (_db.select(
          _db.libraryTitles,
        )..where((row) => row.id.equals(id))).getSingleOrNull();
        if (title == null) return null;
        final chapters = await (_db.select(
          _db.libraryChapters,
        )..where((row) => row.titleId.equals(id))).get();
        await (_db.delete(
          _db.libraryChapters,
        )..where((row) => row.titleId.equals(id))).go();
        await (_db.delete(
          _db.libraryTitles,
        )..where((row) => row.id.equals(id))).go();
        return (title, chapters);
      });

  Future<void> restore((LibraryTitle, List<LibraryChapter>) removed) =>
      _db.transaction(() async {
        await _db
            .into(_db.libraryTitles)
            .insert(removed.$1, mode: InsertMode.insertOrReplace);
        await _db.batch(
          (batch) => batch.insertAll(
            _db.libraryChapters,
            removed.$2,
            mode: InsertMode.insertOrReplace,
          ),
        );
      });

  /// Called by the reader as the user reads. Updates the title's last
  /// chapter if the title is in the library; does nothing otherwise.
  Future<void> recordReading(ChapterReading reading) async {
    if (reading.titleName.isEmpty || reading.pageCount <= 0) return;
    final title = await _byKey(
      libraryTitleKey(reading.host, reading.titleName),
    );
    if (title == null) return;
    final now = _clock();
    final status = LibraryStatus.fromWire(title.status);
    await (_db.update(
      _db.libraryTitles,
    )..where((row) => row.id.equals(title.id))).write(
      LibraryTitlesCompanion(
        lastChapterUrl: Value(reading.chapterUrl),
        lastChapterLabel: Value(reading.chapterLabel),
        lastChapterNumber: Value(reading.chapterNumber),
        lastReadAt: Value(now),
        lastPageIndex: Value(reading.pageIndex),
        lastPageCount: Value(reading.pageCount),
        nextChapterUrl: Value(reading.nextUrl),
        titleUrl: title.titleUrl == null && reading.titleUrl != null
            ? Value(reading.titleUrl)
            : const Value.absent(),
        // Starting a planned title moves it to Reading.
        status: status == LibraryStatus.plan
            ? Value(LibraryStatus.reading.wireName)
            : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  /// Called when a series page is analysed. Refreshes the cover, series URL
  /// and chapter list of a title that is in the library; does nothing for
  /// titles the user did not add.
  Future<void> updateFromTitlePage({
    required String host,
    required String name,
    required String pageUrl,
    required List<LibraryChapterInput> chapters,
    String? coverUrl,
    bool keepMissing = false,
  }) async {
    final title = await _byKey(libraryTitleKey(host, name));
    if (title == null) return;
    await replaceChapters(
      title.id,
      chapters,
      titleUrl: pageUrl,
      coverUrl: coverUrl,
      keepMissing: keepMissing,
    );
  }

  /// Stores the series page's chapter list (newest first) for [titleId].
  /// With [keepMissing] (some list pages could not be read) chapters
  /// stored before and not in [chapters] stay.
  Future<void> replaceChapters(
    int titleId,
    List<LibraryChapterInput> given, {
    String? titleUrl,
    String? coverUrl,
    bool keepMissing = false,
  }) => _db.transaction(() async {
    var chapters = given;
    if (keepMissing) {
      final stored = await (_db.select(
        _db.libraryChapters,
      )..where((row) => row.titleId.equals(titleId))).get();
      chapters = mergeChapterInputs([
        given,
        [
          for (final row in stored)
            (url: row.url, label: row.label, number: row.number),
        ],
      ]);
    }
    await (_db.update(
      _db.libraryTitles,
    )..where((row) => row.id.equals(titleId))).write(
      LibraryTitlesCompanion(
        titleUrl: titleUrl == null ? const Value.absent() : Value(titleUrl),
        coverUrl: coverUrl == null ? const Value.absent() : Value(coverUrl),
        coverReferer: coverUrl == null ? const Value.absent() : Value(titleUrl),
        updatedAt: Value(_clock()),
      ),
    );
    if (chapters.isEmpty) return;
    await (_db.delete(
      _db.libraryChapters,
    )..where((row) => row.titleId.equals(titleId))).go();
    await _db.batch(
      (batch) => batch.insertAll(_db.libraryChapters, [
        for (var i = 0; i < chapters.length; i++)
          LibraryChaptersCompanion.insert(
            titleId: titleId,
            url: chapters[i].url,
            label: chapters[i].label,
            number: Value(chapters[i].number),
            position: i,
          ),
      ], mode: InsertMode.insertOrReplace),
    );
  });

  Stream<List<LibraryChapter>> watchChapters(int titleId) =>
      (_db.select(_db.libraryChapters)
            ..where((row) => row.titleId.equals(titleId))
            ..orderBy([(row) => OrderingTerm.asc(row.position)]))
          .watch();
}

@Riverpod(keepAlive: true)
LibraryRepository libraryRepository(Ref ref) =>
    LibraryRepository(ref.watch(appDatabaseProvider));

// Written by hand like the other Drift-backed streams (DECISIONS.md D10).

/// Library titles with a status, for a home tab.
final libraryShelfProvider = StreamProvider.autoDispose
    .family<List<LibraryTitle>, LibraryStatus>(
      (ref, status) =>
          ref.watch(libraryRepositoryProvider).watchByStatus(status),
    );

/// One title by id, for the title sheet.
final libraryTitleProvider = StreamProvider.autoDispose
    .family<LibraryTitle?, int>(
      (ref, id) => ref.watch(libraryRepositoryProvider).watchById(id),
    );

/// The library entry for (host, name), for "Add to library" buttons.
final libraryEntryProvider = StreamProvider.autoDispose
    .family<LibraryTitle?, ({String host, String name})>(
      (ref, key) =>
          ref.watch(libraryRepositoryProvider).watchTitle(key.host, key.name),
    );

/// A title's chapter list, newest first.
final libraryChaptersProvider = StreamProvider.autoDispose
    .family<List<LibraryChapter>, int>(
      (ref, id) => ref.watch(libraryRepositoryProvider).watchChapters(id),
    );
