import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import '../recipes/recipe_download.dart';
import '../recipes/recipe_file.dart';
import 'site_rule_repository.dart';

part 'recipe_source_repository.g.dart';

/// Recipe files the user added by address (ENGINE.md §7.3). Nothing is
/// downloaded unless the user adds a source or taps Update.
class RecipeSourceRepository {
  RecipeSourceRepository(
    this._db, {
    this.download = downloadRecipeFile,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppDatabase _db;

  /// Fetches a recipe file; replaced in tests.
  final RecipeDownloader download;
  final DateTime Function() _now;

  /// Most sources kept.
  static const int maxSources = 20;

  /// host → selectors, from every source (the first source added wins).
  Map<String, Map<String, String>>? _index;

  Stream<List<RecipeSourceRow>> watchAll() => (_db.select(
    _db.recipeSources,
  )..orderBy([(row) => OrderingTerm.asc(row.addedAt)])).watch();

  /// The selectors a source gives [url]'s host (`setRecipe` argument), or
  /// null.
  Future<Map<String, String>?> recipeFor(String url) async {
    final index = _index ??= await _buildIndex();
    return index[SiteRuleRepository.hostOf(url)];
  }

  Future<Map<String, Map<String, String>>> _buildIndex() async {
    final rows = await (_db.select(
      _db.recipeSources,
    )..orderBy([(row) => OrderingTerm.asc(row.addedAt)])).get();
    final index = <String, Map<String, String>>{};
    for (final row in rows) {
      if (row.recipes.isEmpty) continue;
      try {
        for (final recipe in parseRecipeFile(row.recipes).recipes) {
          for (final host in recipe.hosts) {
            index.putIfAbsent(host, () => recipe.selectors);
          }
        }
      } on RecipeFileException {
        // A stored file that no longer parses gives nothing.
      }
    }
    return index;
  }

  /// Adds [input] as a source and downloads it. Returns the error to show,
  /// or null when it worked.
  Future<String?> add(String input) async {
    final uri = recipeSourceUri(input);
    if (uri == null) return 'Use an https:// address';
    final url = uri.toString();
    final existing = await watchAll().first;
    if (existing.any((row) => row.url == url)) return 'Already added';
    if (existing.length >= maxSources) return 'Too many sources';
    await _db
        .into(_db.recipeSources)
        .insert(RecipeSourcesCompanion.insert(url: url, addedAt: _now()));
    final error = await update(url);
    // A first download that fails leaves nothing worth keeping.
    if (error != null) await remove(url);
    return error;
  }

  /// Downloads [url] again. Returns the error, or null when it worked; on
  /// error the recipes from the last good download stay.
  Future<String?> update(String url) async {
    String? error;
    try {
      final content = await download(Uri.parse(url));
      final file = parseRecipeFile(content);
      if (file.recipes.isEmpty) throw const RecipeFileException('No recipes');
      await (_db.update(
        _db.recipeSources,
      )..where((row) => row.url.equals(url))).write(
        RecipeSourcesCompanion(
          name: Value(file.name),
          recipes: Value(
            writeRecipeFile({
              for (final recipe in file.recipes)
                for (final host in recipe.hosts) host: recipe.selectors,
            }, name: file.name),
          ),
          recipeCount: Value(file.recipes.length),
          updatedAt: Value(_now()),
          error: const Value(null),
        ),
      );
    } on RecipeFileException catch (exception) {
      error = exception.message;
      await (_db.update(_db.recipeSources)..where((row) => row.url.equals(url)))
          .write(RecipeSourcesCompanion(error: Value(error)));
    }
    _index = null;
    return error;
  }

  Future<void> remove(String url) async {
    await (_db.delete(
      _db.recipeSources,
    )..where((row) => row.url.equals(url))).go();
    _index = null;
  }
}

@Riverpod(keepAlive: true)
RecipeSourceRepository recipeSourceRepository(Ref ref) =>
    RecipeSourceRepository(ref.watch(appDatabaseProvider));

final recipeSourcesProvider = StreamProvider<List<RecipeSourceRow>>(
  (ref) => ref.watch(recipeSourceRepositoryProvider).watchAll(),
);
