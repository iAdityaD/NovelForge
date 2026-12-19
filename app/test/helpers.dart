import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:novelforge/core/images/page_image_fetcher.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/db/database_provider.dart';
import 'package:novelforge/data/recipes/recipe_download.dart';
import 'package:novelforge/data/recipes/recipe_file.dart';
import 'package:novelforge/data/repositories/recipe_source_repository.dart';
import 'package:novelforge/engine_host/adblock/filter_download.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/library_update_checker.dart';
import 'package:novelforge/engine_host/page_analyzer.dart';
import 'package:novelforge/features/browser/state/web_views_enabled.dart';

/// In-memory database whose streams close synchronously, so widget tests
/// don't end with pending timers.
AppDatabase createTestDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

/// Overrides every app test needs: a fresh database, no native WebView and
/// no network for reader images.
List<Override> testOverrides({
  AppDatabase? database,
  PageImageFetcher? fetcher,
  FilterDownloader? filterDownloader,
  PageAnalyzer? pageAnalyzer,
  RecipeDownloader? recipeDownloader,
}) => [
  recipeSourceRepositoryProvider.overrideWith(
    (ref) => RecipeSourceRepository(
      ref.watch(appDatabaseProvider),
      download:
          recipeDownloader ??
          (url) async => throw const RecipeFileException('No network in tests'),
    ),
  ),
  appDatabaseProvider.overrideWith((ref) {
    final db = database ?? createTestDatabase();
    ref.onDispose(db.close);
    return db;
  }),
  webViewsEnabledProvider.overrideWithValue(false),
  pageImageFetcherProvider.overrideWithValue(
    fetcher ??
        (url, {required referer, userAgent}) async =>
            throw const PageImageException('No network in tests'),
  ),
  filterDownloaderProvider.overrideWithValue(
    filterDownloader ??
        (url, {etag, lastModified}) async =>
            throw const FilterDownloadException('No network in tests'),
  ),
  pageAnalyzerProvider.overrideWithValue(pageAnalyzer ?? FakePageAnalyzer()),
  // No automatic update check on start; tests run checks themselves.
  startupUpdateCheckProvider.overrideWith((ref) async {}),
];

/// Off-screen page loads answered from a map; unknown pages give nothing.
class FakePageAnalyzer implements PageAnalyzer {
  FakePageAnalyzer([this.pages = const {}, this.collected = const {}]);

  final Map<String, PageAnalysis> pages;

  /// Answers for [collectChapters], by page URL.
  final Map<String, CollectedChapters> collected;
  final List<String> requested = [];

  @override
  Future<PageAnalysis?> analyze(Uri url, {String? userAgent}) async {
    requested.add('$url');
    return pages['$url'];
  }

  @override
  Future<CollectedChapters?> collectChapters(
    Uri url, {
    String? userAgent,
  }) async {
    requested.add('collect $url');
    return collected['$url'];
  }
}
