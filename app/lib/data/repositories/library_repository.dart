import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/library/library_draft.dart';
import '../../core/library/library_status.dart';
import '../../core/library/visit_match.dart';
import '../db/app_database.dart';
import '../db/database_provider.dart';

export '../../core/library/library_draft.dart';

part 'library_repository.g.dart';

/// How far the user says they got, from the add-to-library sheet.
sealed class ProgressChoice {
  const ProgressChoice();
}

/// Leave progress as the reader recorded it.
class ProgressUnchanged extends ProgressChoice {
  const ProgressUnchanged();
}

/// Nothing marked as read.
class ProgressNone extends ProgressChoice {
  const ProgressNone();
}

/// Read up to and including [chapterUrl] (the newest one for "Mark as
/// read").
class ProgressReadThrough extends ProgressChoice {
  const ProgressReadThrough(this.chapterUrl);
  final String chapterUrl;
}

/// What the add-to-library sheet sets besides the series itself.
typedef LibraryDetails = ({
  LibraryStatus status,
  String? language,
  int? score,
  DateTime? startedOn,
  List<String> tags,
  ProgressChoice progress,
});

/// Tags as stored: newline-separated, trimmed, no duplicates (case
/// ignored), at most 30.
String encodeTags(Iterable<String> tags) {
  final seen = <String>{};
  return [
    for (final tag in tags.map((tag) => tag.trim()))
      if (tag.isNotEmpty && tag.length <= 40 && seen.add(tag.toLowerCase()))
        tag,
  ].take(30).join('\n');
}

List<String> decodeTags(String stored) => [
  for (final tag in stored.split('\n'))
    if (tag.trim().isNotEmpty) tag.trim(),
];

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

/// A chapter found after its title was added (Updates screen).
class LibraryUpdate {
  const LibraryUpdate({required this.title, required this.chapter});

  final LibraryTitle title;
  final LibraryChapter chapter;

  /// Not read yet: numbered past the last chapter read, or nothing read.
  bool get isUnread {
    final read = title.lastChapterNumber;
    final number = chapter.number;
    if (title.lastChapterUrl == chapter.url) return false;
    if (read == null || number == null) return title.lastChapterUrl == null;
    return number > read;
  }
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

  /// The library comic [url] belongs to, live: its title page, one of its
  /// stored chapters, or a page under its address (see [isUnderTitle]).
  Stream<LibraryTitle?> watchOwner(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return Stream.value(null);
    final bare = uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
    final target = comparableUrl(url);
    return (_db.select(_db.libraryTitles)
          ..where((row) => row.host.equals(bare) | row.host.equals(uri.host)))
        .watch()
        .asyncMap((titles) async {
          for (final title in titles) {
            final titleUrl = title.titleUrl;
            if (titleUrl != null &&
                (comparableUrl(titleUrl) == target ||
                    isUnderTitle(url, titleUrl))) {
              return title;
            }
          }
          for (final title in titles) {
            final chapters = await (_db.select(
              _db.libraryChapters,
            )..where((row) => row.titleId.equals(title.id))).get();
            if (chapters.any((row) => comparableUrl(row.url) == target)) {
              return title;
            }
          }
          return null;
        });
  }

  /// Called when a page finishes loading in a normal tab. When [url] is a
  /// chapter of a comic in the library (one of its stored chapters, or a
  /// page under the comic's own address), marks it read and makes it the
  /// title's last chapter. Returns the title, or null for every other page:
  /// nothing about pages outside the library is stored (D35).
  Future<LibraryTitle?> recordVisit({
    required String url,
    String pageTitle = '',
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    final bare = uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
    final target = comparableUrl(url);
    final titles = await (_db.select(
      _db.libraryTitles,
    )..where((row) => row.host.equals(bare) | row.host.equals(uri.host))).get();
    for (final title in titles) {
      final titleUrl = title.titleUrl;
      if (titleUrl != null && comparableUrl(titleUrl) == target) continue;
      final chapters =
          await (_db.select(_db.libraryChapters)
                ..where((row) => row.titleId.equals(title.id))
                ..orderBy([(row) => OrderingTerm.asc(row.position)]))
              .get();
      var chapter = chapters
          .where((row) => comparableUrl(row.url) == target)
          .firstOrNull;
      if (chapter == null) {
        if (titleUrl == null || !isUnderTitle(url, titleUrl)) continue;
        chapter = await _addVisitedChapter(title.id, chapters, url, pageTitle);
      }
      await _markRead(title, chapter);
      return title;
    }
    return null;
  }

  /// Adds a chapter page the stored list did not have, in number order.
  /// It is not an update (found_at stays empty): the user found it.
  Future<LibraryChapter> _addVisitedChapter(
    int titleId,
    List<LibraryChapter> stored,
    String url,
    String pageTitle,
  ) => _db.transaction(() async {
    final added = (
      url: url,
      label: chapterLabelFor(url, pageTitle),
      number: chapterNumberIn(pageTitle) ?? chapterNumberIn(url),
    );
    final merged = mergeChapterInputs([
      [
        for (final row in stored)
          (url: row.url, label: row.label, number: row.number),
      ],
      [added],
    ]);
    final foundAt = {for (final row in stored) row.url: row.foundAt};
    await (_db.delete(
      _db.libraryChapters,
    )..where((row) => row.titleId.equals(titleId))).go();
    await _db.batch(
      (batch) => batch.insertAll(_db.libraryChapters, [
        for (var i = 0; i < merged.length; i++)
          LibraryChaptersCompanion.insert(
            titleId: titleId,
            url: merged[i].url,
            label: merged[i].label,
            number: Value(merged[i].number),
            position: i,
            foundAt: Value(foundAt[merged[i].url]),
          ),
      ], mode: InsertMode.insertOrReplace),
    );
    return (_db.select(_db.libraryChapters)
          ..where((row) => row.titleId.equals(titleId) & row.url.equals(url)))
        .getSingle();
  });

  /// Opening a chapter counts as reading it: one finished page, so the
  /// title's "Continue" goes to the chapter after it.
  Future<void> _markRead(LibraryTitle title, LibraryChapter chapter) async {
    final now = _clock();
    await _db
        .into(_db.readingProgress)
        .insertOnConflictUpdate(
          ReadingProgressCompanion.insert(
            chapterUrl: chapter.url,
            host: title.host,
            titleName: Value(title.name),
            chapterLabel: Value(chapter.label),
            pageIndex: 0,
            pageCount: 1,
            updatedAt: now,
          ),
        );
    final status = LibraryStatus.fromWire(title.status);
    await (_db.update(
      _db.libraryTitles,
    )..where((row) => row.id.equals(title.id))).write(
      LibraryTitlesCompanion(
        lastChapterUrl: Value(chapter.url),
        lastChapterLabel: Value(chapter.label),
        lastChapterNumber: Value(chapter.number),
        lastReadAt: Value(now),
        lastPageIndex: const Value(0),
        lastPageCount: const Value(1),
        nextChapterUrl: const Value(null),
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
    // Keep when each chapter was first found; chapters new since the last
    // look are updates, unless this is the first list stored.
    final before = await (_db.select(
      _db.libraryChapters,
    )..where((row) => row.titleId.equals(titleId))).get();
    final foundBefore = {for (final row in before) row.url: row.foundAt};
    final now = _clock();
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
            foundAt: Value(
              foundBefore.containsKey(chapters[i].url)
                  ? foundBefore[chapters[i].url]
                  : before.isEmpty
                  ? null
                  : now,
            ),
          ),
      ], mode: InsertMode.insertOrReplace),
    );
  });

  /// Adds [draft] with [details], or updates the entry it already has.
  /// Returns the title id.
  Future<int> save(LibraryDraft draft, LibraryDetails details) =>
      _db.transaction(() async {
        final id = await add(
          name: draft.name,
          host: draft.host,
          titleUrl: draft.titleUrl,
          coverUrl: draft.coverUrl,
          coverReferer: draft.coverReferer,
          status: details.status,
        );
        if (draft.chapters.isNotEmpty) {
          await replaceChapters(id, draft.chapters, keepMissing: true);
        }
        await setDetails(id, details);
        return id;
      });

  /// Sets the sheet's fields on title [id].
  Future<void> setDetails(int id, LibraryDetails details) =>
      _db.transaction(() async {
        final title = await (_db.select(
          _db.libraryTitles,
        )..where((row) => row.id.equals(id))).getSingleOrNull();
        if (title == null) return;
        var progress = const LibraryTitlesCompanion();
        switch (details.progress) {
          case ProgressUnchanged():
            break;
          case ProgressNone():
            progress = LibraryTitlesCompanion(
              readThroughUrl: const Value(null),
              // Progress that only came from the sheet goes with it.
              lastChapterUrl: title.lastReadAt == null
                  ? const Value(null)
                  : const Value.absent(),
              lastChapterLabel: title.lastReadAt == null
                  ? const Value('')
                  : const Value.absent(),
              lastChapterNumber: title.lastReadAt == null
                  ? const Value(null)
                  : const Value.absent(),
              lastPageCount: title.lastReadAt == null
                  ? const Value(0)
                  : const Value.absent(),
            );
          case ProgressReadThrough(:final chapterUrl):
            final chapter =
                await (_db.select(_db.libraryChapters)..where(
                      (row) =>
                          row.titleId.equals(id) & row.url.equals(chapterUrl),
                    ))
                    .getSingleOrNull();
            progress = LibraryTitlesCompanion(
              readThroughUrl: Value(chapterUrl),
              // The chapter counts as finished: Continue goes past it.
              lastChapterUrl: Value(chapterUrl),
              lastChapterLabel: Value(chapter?.label ?? ''),
              lastChapterNumber: Value(chapter?.number),
              lastPageIndex: const Value(0),
              lastPageCount: const Value(1),
              nextChapterUrl: const Value(null),
            );
        }
        await (_db.update(
          _db.libraryTitles,
        )..where((row) => row.id.equals(id))).write(
          progress.copyWith(
            status: Value(details.status.wireName),
            language: Value(details.language),
            score: Value(details.score),
            startedOn: Value(details.startedOn),
            tags: Value(encodeTags(details.tags)),
            updatedAt: Value(_clock()),
          ),
        );
      });

  /// Moves library title [fromId] to the series in [draft] (another site
  /// or a new address), keeping status, score, tags and dates. Progress
  /// carries over by chapter number. Returns the title id; an entry the
  /// draft already had is merged into it.
  Future<int> migrate(int fromId, LibraryDraft draft) =>
      _db.transaction(() async {
        final from = await (_db.select(
          _db.libraryTitles,
        )..where((row) => row.id.equals(fromId))).getSingleOrNull();
        if (from == null) throw StateError('No library title $fromId');
        final key = libraryTitleKey(draft.host, draft.name);
        final existing = await _byKey(key);
        if (existing != null && existing.id != fromId) {
          await (_db.delete(
            _db.libraryTitles,
          )..where((row) => row.id.equals(existing.id))).go();
        }
        LibraryChapterInput? match;
        final number = from.lastChapterNumber;
        if (number != null) {
          for (final chapter in draft.chapters) {
            if (chapter.number == number) match = chapter;
          }
        }
        final finished =
            from.lastPageCount > 0 &&
            from.lastPageIndex >= from.lastPageCount - 1;
        await (_db.update(
          _db.libraryTitles,
        )..where((row) => row.id.equals(fromId))).write(
          LibraryTitlesCompanion(
            titleKey: Value(key),
            name: Value(draft.name),
            host: Value(draft.host),
            titleUrl: Value(draft.titleUrl),
            coverUrl: Value(draft.coverUrl ?? from.coverUrl),
            coverReferer: Value(
              draft.coverUrl == null ? from.coverReferer : draft.coverReferer,
            ),
            lastChapterUrl: Value(match?.url),
            readThroughUrl: Value(match != null && finished ? match.url : null),
            nextChapterUrl: const Value(null),
            tags: Value(encodeTags([...decodeTags(from.tags), ...draft.tags])),
            updatedAt: Value(_clock()),
          ),
        );
        await (_db.delete(
          _db.libraryChapters,
        )..where((row) => row.titleId.equals(fromId))).go();
        if (draft.chapters.isNotEmpty) {
          await replaceChapters(fromId, draft.chapters);
        }
        return fromId;
      });

  /// Every tag used in the library, for suggestions.
  Future<List<String>> knownTags() async {
    final rows = await _db.select(_db.libraryTitles).get();
    final tags = <String, String>{};
    for (final row in rows) {
      for (final tag in decodeTags(row.tags)) {
        tags.putIfAbsent(tag.toLowerCase(), () => tag);
      }
    }
    return tags.values.toList()..sort();
  }

  /// Every library title, for Library's All tab and sorting.
  Stream<List<LibraryTitle>> watchAll() => (_db.select(
    _db.libraryTitles,
  )..orderBy([(row) => OrderingTerm.asc(row.name)])).watch();

  Future<void> setTrackUpdates(int id, bool track) =>
      (_db.update(_db.libraryTitles)..where((row) => row.id.equals(id))).write(
        LibraryTitlesCompanion(trackUpdates: Value(track)),
      );

  /// Chapters found after their title was added, newest first, for the
  /// Updates screen. Only titles that track updates.
  Stream<List<LibraryUpdate>> watchUpdates({int limit = 300}) {
    final query =
        _db.select(_db.libraryChapters).join([
            innerJoin(
              _db.libraryTitles,
              _db.libraryTitles.id.equalsExp(_db.libraryChapters.titleId),
            ),
          ])
          ..where(
            _db.libraryChapters.foundAt.isNotNull() &
                _db.libraryTitles.trackUpdates.equals(true),
          )
          ..orderBy([
            OrderingTerm.desc(_db.libraryChapters.foundAt),
            OrderingTerm.asc(_db.libraryChapters.position),
          ])
          ..limit(limit);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          LibraryUpdate(
            title: row.readTable(_db.libraryTitles),
            chapter: row.readTable(_db.libraryChapters),
          ),
      ],
    );
  }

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

/// Every library title.
final libraryAllProvider = StreamProvider.autoDispose<List<LibraryTitle>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchAll(),
);

/// New chapters of tracked titles, newest first.
final libraryUpdatesProvider = StreamProvider.autoDispose<List<LibraryUpdate>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchUpdates(),
);

/// A title's chapter list, newest first.
final libraryChaptersProvider = StreamProvider.autoDispose
    .family<List<LibraryChapter>, int>(
      (ref, id) => ref.watch(libraryRepositoryProvider).watchChapters(id),
    );

/// The library comic a page belongs to, for the browser header (D35).
final libraryOwnerProvider = StreamProvider.autoDispose
    .family<LibraryTitle?, String>(
      (ref, url) => ref.watch(libraryRepositoryProvider).watchOwner(url),
    );
