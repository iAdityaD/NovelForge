import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../core/library/library_status.dart';

part 'app_database.g.dart';

/// Browsing history (ARCHITECTURE.md, data model).
@DataClassName('HistoryEntry')
class HistoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get url => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  DateTimeColumn get visitedAt => dateTime()();
}

@DataClassName('Bookmark')
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get url => text().unique()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get folder => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Open normal tabs, saved so the session can be restored. Private tabs are
/// never written here.
@DataClassName('SessionTab')
class SessionTabs extends Table {
  TextColumn get id => text()();
  TextColumn get url => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  IntColumn get position => integer()();
  BoolColumn get desktopMode => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Sites (and app tools) the user pinned to the home page, in their order.
/// Tool shortcuts use a `novelforge:` URL such as `novelforge:bookmarks`.
@DataClassName('Shortcut')
class Shortcuts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get url => text().unique()();
  TextColumn get title => text()();
  IntColumn get position => integer()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Site icons the WebView already loaded while browsing (never fetched
/// separately), keyed by host. PNG bytes, capped in size.
@DataClassName('StoredSiteIcon')
class SiteIcons extends Table {
  TextColumn get host => text()();
  BlobColumn get png => blob()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {host};
}

/// Per-site choices from the page menu, keyed by host. A null column means
/// "follow the global setting".
@DataClassName('SitePref')
class SitePrefs extends Table {
  TextColumn get host => text()();
  BoolColumn get autoReader => boolean().nullable()();

  /// Reader mode last used on this site (`vertical`, `paged_ltr`,
  /// `paged_rtl`); null until the user reads there. Schema v4.
  TextColumn get readingMode => text().nullable()();

  /// Ad-blocker on this site; null follows the global switch. Schema v6.
  BoolColumn get adBlock => boolean().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {host};
}

/// Downloaded filter lists (EasyList, EasyPrivacy), kept as text and
/// compiled on start. Schema v6.
@DataClassName('FilterListRow')
class FilterLists extends Table {
  TextColumn get id => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get content => text().nullable()();

  /// When the content last changed.
  DateTimeColumn get updatedAt => dateTime().nullable()();

  /// When the server was last asked for a newer copy.
  DateTimeColumn get checkedAt => dateTime().nullable()();
  TextColumn get etag => text().nullable()();
  TextColumn get lastModified => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// The user's choices for redirects and new windows from one site to
/// another: allow or block. Schema v6.
@DataClassName('RedirectRule')
class RedirectRules extends Table {
  TextColumn get fromHost => text()();
  TextColumn get toHost => text()();
  BoolColumn get allow => boolean()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {fromHost, toHost};
}

/// Global browser settings as key/value text (small and rarely written).
@DataClassName('AppSetting')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Where the user is in each chapter they opened in the reader, keyed by
/// the chapter page URL. Drives resume and "Recently read". Private tabs
/// never write here.
@DataClassName('ReadingProgressEntry')
class ReadingProgress extends Table {
  TextColumn get chapterUrl => text()();
  TextColumn get host => text()();
  TextColumn get titleName => text().withDefault(const Constant(''))();
  TextColumn get chapterLabel => text().withDefault(const Constant(''))();
  IntColumn get pageIndex => integer()();
  IntColumn get pageCount => integer()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {chapterUrl};
}

/// A series the user added to the library (M4.5). One source each: the
/// site it was read on. Identified by [titleKey] (host + name).
@DataClassName('LibraryTitle')
class LibraryTitles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get titleKey => text().unique()();
  TextColumn get name => text()();
  TextColumn get host => text()();

  /// The series page, once known (from a title page or a chapter's
  /// "all chapters" link).
  TextColumn get titleUrl => text().nullable()();
  TextColumn get coverUrl => text().nullable()();

  /// Page the cover was seen on; sent as Referer when loading it.
  TextColumn get coverReferer => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('reading'))();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get lastChapterUrl => text().nullable()();
  TextColumn get lastChapterLabel => text().withDefault(const Constant(''))();
  RealColumn get lastChapterNumber => real().nullable()();
  DateTimeColumn get lastReadAt => dateTime().nullable()();
  IntColumn get lastPageIndex => integer().withDefault(const Constant(0))();
  IntColumn get lastPageCount => integer().withDefault(const Constant(0))();
  TextColumn get nextChapterUrl => text().nullable()();

  /// From the add-to-library sheet (v7): translated language code
  /// (`en`, `ja`, …), score 1–10, the day the user started, tags
  /// (newline-separated), and the chapter the user marked as read up to.
  TextColumn get language => text().nullable()();
  IntColumn get score => integer().nullable()();
  DateTimeColumn get startedOn => dateTime().nullable()();
  TextColumn get tags => text().withDefault(const Constant(''))();
  TextColumn get readThroughUrl => text().nullable()();

  /// Whether new chapters of this title show in Updates (v11).
  BoolColumn get trackUpdates => boolean().withDefault(const Constant(true))();
}

/// Chapters listed on a library title's series page, newest first.
@DataClassName('LibraryChapter')
class LibraryChapters extends Table {
  IntColumn get titleId =>
      integer().references(LibraryTitles, #id, onDelete: KeyAction.cascade)();
  TextColumn get url => text()();
  TextColumn get label => text()();
  RealColumn get number => real().nullable()();
  IntColumn get position => integer()();

  /// When a later look at the series page first listed this chapter (v11).
  /// Null for chapters that were there when the title was added, so adding
  /// a long series does not fill Updates.
  DateTimeColumn get foundAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {titleId, url};
}

/// Reader settings chosen for one series (v7), as JSON; the defaults live
/// in `app_settings`.
@DataClassName('ReaderPrefsRow')
class ReaderPrefs extends Table {
  TextColumn get titleKey => text()();
  TextColumn get settings => text()();

  @override
  Set<Column<Object>> get primaryKey => {titleKey};
}

/// "Fix this page" rules (v8), keyed by host (without `www.`). Each column
/// is a CSS selector made by the engine's picker; null means "let the
/// heuristics decide". See ENGINE.md §7.
@DataClassName('SiteRuleRow')
class SiteRules extends Table {
  TextColumn get host => text()();
  TextColumn get content => text().nullable()();
  TextColumn get next => text().nullable()();
  TextColumn get prev => text().nullable()();

  /// The rule's selectors stopped matching on the last page checked.
  BoolColumn get stale => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {host};
}

/// What the engine said about a page and what the user fixed it to (v8),
/// for tuning heuristics later (ENGINE.md §10). Stays on the device.
@DataClassName('CorrectionRow')
class Corrections extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get host => text()();
  TextColumn get url => text()();
  DateTimeColumn get createdAt => dateTime()();

  /// The engine's page kind and its confidence before the fix.
  TextColumn get engineKind => text()();
  RealColumn get engineConfidence => real()();
  IntColumn get enginePageCount => integer()();
  TextColumn get engineNext => text().nullable()();

  /// The rule as saved, JSON.
  TextColumn get rule => text()();
  IntColumn get rulePageCount => integer()();
}

/// Recipes the engine learned from pages the user opened (v9), keyed by
/// host (without `www.`). [active] is in use; [candidate] is a newer
/// recipe that takes over once [candidateHits] pages agree on it. Both are
/// JSON maps of CSS selectors. See ENGINE.md §7.2.
@DataClassName('LearnedRecipeRow')
class LearnedRecipes extends Table {
  TextColumn get host => text()();
  TextColumn get active => text().nullable()();
  TextColumn get candidate => text().nullable()();
  IntColumn get candidateHits => integer().withDefault(const Constant(0))();

  /// Times a page confirmed [active], and when it last changed.
  IntColumn get confirmations => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {host};
}

/// Recipe files the user added by address (v10, ENGINE.md §7.3). The
/// parsed recipes are kept as a recipe file ([recipes]) so they work
/// offline until the next update.
@DataClassName('RecipeSourceRow')
class RecipeSources extends Table {
  TextColumn get url => text()();
  TextColumn get name => text().nullable()();
  TextColumn get recipes => text().withDefault(const Constant(''))();
  IntColumn get recipeCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  /// Why the last update failed, or null.
  TextColumn get error => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {url};
}

@DriftDatabase(
  tables: [
    HistoryEntries,
    Bookmarks,
    SessionTabs,
    Shortcuts,
    SiteIcons,
    SitePrefs,
    AppSettings,
    ReadingProgress,
    LibraryTitles,
    LibraryChapters,
    FilterLists,
    RedirectRules,
    ReaderPrefs,
    SiteRules,
    Corrections,
    LearnedRecipes,
    RecipeSources,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the on-device database file.
  factory AppDatabase.open() => AppDatabase(
    driftDatabase(
      name: 'novelforge',
      // The web build keeps the database in the browser (OPFS or
      // IndexedDB) through SQLite compiled to WebAssembly (D32).
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    ),
  );

  @override
  int get schemaVersion => 12;

  /// The app keeps no browsing history and tracks reading only for titles
  /// the user added to the library (D35). Deletes visited pages, the
  /// History shortcut, and
  /// reading progress of series that are not in the library.
  Future<void> forgetBrowsing() => transaction(() async {
    await delete(historyEntries).go();
    await (delete(
      shortcuts,
    )..where((row) => row.url.equals('novelforge:history'))).go();
    final keys = {
      for (final title in await select(libraryTitles).get()) title.titleKey,
    };
    final progress = await select(readingProgress).get();
    for (final row in progress) {
      if (keys.contains(libraryTitleKey(row.host, row.titleName))) continue;
      await (delete(
        readingProgress,
      )..where((entry) => entry.chapterUrl.equals(row.chapterUrl))).go();
    }
  });

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await customStatement(
        'CREATE INDEX history_visited_at ON history_entries (visited_at)',
      );
      await customStatement(
        'CREATE INDEX reading_progress_updated_at '
        'ON reading_progress (updated_at)',
      );
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.createTable(shortcuts);
        await migrator.createTable(siteIcons);
      }
      if (from < 3) {
        await migrator.createTable(sitePrefs);
        await migrator.createTable(appSettings);
      }
      if (from < 4) {
        // v3 databases have site_prefs without the new column.
        if (from == 3) {
          await migrator.addColumn(sitePrefs, sitePrefs.readingMode);
        }
        await migrator.createTable(readingProgress);
        await customStatement(
          'CREATE INDEX reading_progress_updated_at '
          'ON reading_progress (updated_at)',
        );
      }
      if (from < 5) {
        await migrator.createTable(libraryTitles);
        await migrator.createTable(libraryChapters);
      }
      if (from < 6) {
        // site_prefs exists from v3; before that it was just created with
        // every column.
        if (from >= 3) await migrator.addColumn(sitePrefs, sitePrefs.adBlock);
        await migrator.createTable(filterLists);
        await migrator.createTable(redirectRules);
      }
      if (from < 7) {
        // library_titles exists from v5; before that it was just created
        // with every column.
        if (from >= 5) {
          await migrator.addColumn(libraryTitles, libraryTitles.language);
          await migrator.addColumn(libraryTitles, libraryTitles.score);
          await migrator.addColumn(libraryTitles, libraryTitles.startedOn);
          await migrator.addColumn(libraryTitles, libraryTitles.tags);
          await migrator.addColumn(libraryTitles, libraryTitles.readThroughUrl);
        }
        await migrator.createTable(readerPrefs);
      }
      if (from < 8) {
        await migrator.createTable(siteRules);
        await migrator.createTable(corrections);
      }
      if (from < 9) await migrator.createTable(learnedRecipes);
      if (from < 10) await migrator.createTable(recipeSources);
      if (from < 11 && from >= 5) {
        await migrator.addColumn(libraryTitles, libraryTitles.trackUpdates);
        await migrator.addColumn(libraryChapters, libraryChapters.foundAt);
      }
      if (from < 12) await forgetBrowsing();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
