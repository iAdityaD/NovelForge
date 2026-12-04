import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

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
/// Tool shortcuts use a `novelforge:` URL such as `novelforge:history`.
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

  @override
  Set<Column<Object>> get primaryKey => {host};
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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the on-device database file.
  factory AppDatabase.open() => AppDatabase(driftDatabase(name: 'novelforge'));

  @override
  int get schemaVersion => 4;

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
    },
  );
}
