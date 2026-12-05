import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/url/search_engine.dart';
import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'browser_settings_repository.g.dart';

/// Global switches from the page menu, and per-site overrides.
class BrowserSettingsRepository {
  BrowserSettingsRepository(this._db);

  final AppDatabase _db;

  static const String autoReaderKey = 'auto_reader';
  static const String recentReadLimitKey = 'recent_read_limit';
  static const String readerBackgroundKey = 'reader_background';
  static const String adBlockKey = 'ad_block';
  static const String blockRedirectsKey = 'block_redirects';
  static const String searchEngineKey = 'search_engine';
  static const String learnRecipesKey = 'learn_recipes';

  /// Choices for the "Recently read" limit.
  static const List<int> recentReadLimits = [5, 10, 20, 50];

  Stream<String?> _watchValue(String key) =>
      (_db.select(_db.appSettings)..where((setting) => setting.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<void> _setValue(String key, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );

  /// How many chapters the home page lists under "Recently read".
  Stream<int> watchRecentReadLimit() => _watchValue(recentReadLimitKey).map(
    (value) => recentReadLimits.contains(int.tryParse(value ?? ''))
        ? int.parse(value!)
        : 10,
  );

  Future<void> setRecentReadLimit(int limit) =>
      _setValue(recentReadLimitKey, '$limit');

  /// Reader background name (see the reader's ReaderBackground), or null.
  Stream<String?> watchReaderBackground() => _watchValue(readerBackgroundKey);

  Future<void> setReaderBackground(String name) =>
      _setValue(readerBackgroundKey, name);

  /// Reader mode remembered for [host], or null.
  Future<String?> siteReadingMode(String host) async => (await (_db.select(
    _db.sitePrefs,
  )..where((pref) => pref.host.equals(host))).getSingleOrNull())?.readingMode;

  /// Remembers [mode] for [host], keeping its other choices.
  Future<void> setSiteReadingMode(String host, String mode) async {
    if (host.isEmpty) return;
    await _db.transaction(() async {
      final updated =
          await (_db.update(_db.sitePrefs)
                ..where((pref) => pref.host.equals(host)))
              .write(SitePrefsCompanion(readingMode: Value(mode)));
      if (updated == 0) {
        await _db
            .into(_db.sitePrefs)
            .insert(
              SitePrefsCompanion.insert(host: host, readingMode: Value(mode)),
            );
      }
    });
  }

  Stream<bool> _watchSwitch(String key) =>
      _watchValue(key).map((value) => value == null || value == 'true');

  /// The ad-blocker for every site. On by default.
  Stream<bool> watchAdBlock() => _watchSwitch(adBlockKey);

  Future<void> setAdBlock({required bool enabled}) =>
      _setValue(adBlockKey, '$enabled');

  /// Whether redirects and new windows to other sites are stopped unless
  /// the user allowed them. On by default.
  Stream<bool> watchBlockRedirects() => _watchSwitch(blockRedirectsKey);

  Future<void> setBlockRedirects({required bool enabled}) =>
      _setValue(blockRedirectsKey, '$enabled');

  /// Ad-blocker override for [host], or null to follow the global switch.
  Stream<bool?> watchSiteAdBlock(String host) =>
      (_db.select(_db.sitePrefs)..where((pref) => pref.host.equals(host)))
          .watchSingleOrNull()
          .map((row) => row?.adBlock);

  /// Hosts where the user turned the ad-blocker off.
  Stream<Set<String>> watchAdBlockOffHosts() =>
      (_db.select(_db.sitePrefs)..where((pref) => pref.adBlock.equals(false)))
          .watch()
          .map((rows) => {for (final row in rows) row.host});

  /// Sets or clears (null) the ad-blocker override for [host].
  Future<void> setSiteAdBlock(String host, {required bool? enabled}) async {
    if (host.isEmpty) return;
    await _db.transaction(() async {
      final updated =
          await (_db.update(_db.sitePrefs)
                ..where((pref) => pref.host.equals(host)))
              .write(SitePrefsCompanion(adBlock: Value(enabled)));
      if (updated == 0 && enabled != null) {
        await _db
            .into(_db.sitePrefs)
            .insert(
              SitePrefsCompanion.insert(host: host, adBlock: Value(enabled)),
            );
      }
    });
  }

  /// Whether sure pages teach recipes for their site (developer option,
  /// ENGINE.md §7.2). Off by default.
  Stream<bool> watchLearnRecipes() =>
      _watchValue(learnRecipesKey).map((value) => value == 'true');

  Future<void> setLearnRecipes({required bool enabled}) =>
      _setValue(learnRecipesKey, '$enabled');

  Stream<SearchEngine> watchSearchEngine() =>
      _watchValue(searchEngineKey).map(SearchEngine.fromWire);

  Future<void> setSearchEngine(SearchEngine engine) =>
      _setValue(searchEngineKey, engine.wireName);

  /// Whether reader mode is offered on its own when a chapter is found.
  /// On by default.
  Stream<bool> watchAutoReader() =>
      (_db.select(_db.appSettings)
            ..where((setting) => setting.key.equals(autoReaderKey)))
          .watchSingleOrNull()
          .map((row) => row == null || row.value == 'true');

  Future<void> setAutoReader({required bool enabled}) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: autoReaderKey, value: '$enabled'),
      );

  /// The override for [host], or null to follow the global setting.
  Stream<bool?> watchSiteAutoReader(String host) =>
      (_db.select(_db.sitePrefs)..where((pref) => pref.host.equals(host)))
          .watchSingleOrNull()
          .map((row) => row?.autoReader);

  /// Sets or clears (null) the override for [host].
  Future<void> setSiteAutoReader(String host, {required bool? enabled}) async {
    if (host.isEmpty) return;
    await _db.transaction(() async {
      final updated =
          await (_db.update(_db.sitePrefs)
                ..where((pref) => pref.host.equals(host)))
              .write(SitePrefsCompanion(autoReader: Value(enabled)));
      if (updated == 0 && enabled != null) {
        await _db
            .into(_db.sitePrefs)
            .insert(
              SitePrefsCompanion.insert(host: host, autoReader: Value(enabled)),
            );
      }
    });
  }
}

@Riverpod(keepAlive: true)
BrowserSettingsRepository browserSettingsRepository(Ref ref) =>
    BrowserSettingsRepository(ref.watch(appDatabaseProvider));

// Written by hand like the other Drift-backed streams (DECISIONS.md D10).

/// Global "Auto reader mode".
final autoReaderProvider = StreamProvider<bool>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchAutoReader(),
);

/// "Recently read" limit on the home page.
final recentReadLimitProvider = StreamProvider<int>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchRecentReadLimit(),
);

/// Reader background name, or null for the default.
final readerBackgroundProvider = StreamProvider<String?>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchReaderBackground(),
);

/// Global ad-blocker switch.
final adBlockProvider = StreamProvider<bool>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchAdBlock(),
);

/// Global "Block redirects to other sites" switch.
final learnRecipesProvider = StreamProvider<bool>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchLearnRecipes(),
);

final blockRedirectsProvider = StreamProvider<bool>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchBlockRedirects(),
);

/// Hosts where the user turned the ad-blocker off.
final adBlockOffHostsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchAdBlockOffHosts(),
);

/// Per-site ad-blocker override, by host.
final siteAdBlockProvider = StreamProvider.autoDispose.family<bool?, String>(
  (ref, host) =>
      ref.watch(browserSettingsRepositoryProvider).watchSiteAdBlock(host),
);

/// Per-site "Auto reader mode" override, by host.
final siteAutoReaderProvider = StreamProvider.autoDispose.family<bool?, String>(
  (ref, host) =>
      ref.watch(browserSettingsRepositoryProvider).watchSiteAutoReader(host),
);

/// What applies on [host]: its override, else the global setting.
final effectiveAutoReaderProvider = Provider.autoDispose.family<bool, String>((
  ref,
  host,
) {
  return resolveAutoReader(
    site: ref.watch(siteAutoReaderProvider(host)).value,
    global: ref.watch(autoReaderProvider).value,
  );
});

/// A site's override wins; otherwise the global setting, on by default.
bool resolveAutoReader({required bool? site, required bool? global}) =>
    site ?? global ?? true;

/// The address bar's search engine; DuckDuckGo until the user picks one.
final searchEngineProvider = StreamProvider<SearchEngine>(
  (ref) => ref.watch(browserSettingsRepositoryProvider).watchSearchEngine(),
);
