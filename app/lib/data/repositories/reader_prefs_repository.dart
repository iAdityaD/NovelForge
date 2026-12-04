import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'reader_prefs_repository.g.dart';

/// Reader settings as the reader saves them (JSON, see the reader's
/// ReaderSettings): defaults for every series, and per-series overrides
/// keyed by the library title key.
class ReaderPrefsRepository {
  ReaderPrefsRepository(this._db);

  final AppDatabase _db;

  static const String defaultsKey = 'reader_defaults';

  Stream<String?> watchDefaults() =>
      (_db.select(_db.appSettings)
            ..where((setting) => setting.key.equals(defaultsKey)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<void> setDefaults(String json) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: defaultsKey, value: json),
      );

  Stream<String?> watchSeries(String titleKey) =>
      (_db.select(_db.readerPrefs)
            ..where((row) => row.titleKey.equals(titleKey)))
          .watchSingleOrNull()
          .map((row) => row?.settings);

  Future<void> setSeries(String titleKey, String json) => _db
      .into(_db.readerPrefs)
      .insertOnConflictUpdate(
        ReaderPrefsCompanion.insert(titleKey: titleKey, settings: json),
      );

  Future<void> clearSeries(String titleKey) => (_db.delete(
    _db.readerPrefs,
  )..where((row) => row.titleKey.equals(titleKey))).go();
}

@Riverpod(keepAlive: true)
ReaderPrefsRepository readerPrefsRepository(Ref ref) =>
    ReaderPrefsRepository(ref.watch(appDatabaseProvider));

// Written by hand like the other Drift-backed streams (DECISIONS.md D10).

/// Default reader settings (JSON), or null before the user changed any.
final readerDefaultsProvider = StreamProvider<String?>(
  (ref) => ref.watch(readerPrefsRepositoryProvider).watchDefaults(),
);

/// A series' own reader settings (JSON), or null.
final seriesReaderPrefsProvider = StreamProvider.autoDispose
    .family<String?, String>(
      (ref, titleKey) =>
          ref.watch(readerPrefsRepositoryProvider).watchSeries(titleKey),
    );
