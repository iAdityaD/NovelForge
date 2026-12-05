import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import 'site_rule_repository.dart';

part 'learned_recipe_repository.g.dart';

/// Recipes the engine learned from pages the user opened (ENGINE.md §7.2),
/// one per host. Recipes are stored as JSON strings of CSS selectors; the
/// engine host turns them into `setRecipe` arguments.
///
/// A recipe is used once [hitsToUse] pages agreed on it. When a site
/// changes, pages start teaching a different recipe; once [hitsToUse]
/// pages agree on that one it replaces the old one (self-repair).
class LearnedRecipeRepository {
  LearnedRecipeRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Pages that must teach the same recipe before it is used.
  static const int hitsToUse = 2;

  /// Most hosts kept; the least recently changed go first.
  static const int maxHosts = 500;

  static String hostOf(String url) => SiteRuleRepository.hostOf(url);

  SimpleSelectStatement<$LearnedRecipesTable, LearnedRecipeRow> _host(
    String host,
  ) => _db.select(_db.learnedRecipes)..where((row) => row.host.equals(host));

  /// The recipe in use for [url]'s host (JSON), or null.
  Future<String?> activeFor(String url) async =>
      (await _host(hostOf(url)).getSingleOrNull())?.active;

  Stream<List<LearnedRecipeRow>> watchAll() => (_db.select(
    _db.learnedRecipes,
  )..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])).watch();

  /// Records that a page on [url]'s host taught [recipe] (JSON). Returns
  /// true when the recipe in use changed.
  Future<bool> observe(String url, String recipe) => _db.transaction(() async {
    final host = hostOf(url);
    if (host.isEmpty) return false;
    final row = await _host(host).getSingleOrNull();
    final now = _now();
    if (row?.active == recipe) {
      await (_db.update(
        _db.learnedRecipes,
      )..where((r) => r.host.equals(host))).write(
        LearnedRecipesCompanion(
          confirmations: Value(row!.confirmations + 1),
          candidate: const Value(null),
          candidateHits: const Value(0),
        ),
      );
      return false;
    }
    final hits = row?.candidate == recipe ? row!.candidateHits + 1 : 1;
    final promote = hits >= hitsToUse;
    await _db
        .into(_db.learnedRecipes)
        .insertOnConflictUpdate(
          LearnedRecipesCompanion.insert(
            host: host,
            active: Value(promote ? recipe : row?.active),
            candidate: Value(promote ? null : recipe),
            candidateHits: Value(promote ? 0 : hits),
            confirmations: Value(promote ? hits : (row?.confirmations ?? 0)),
            updatedAt: now,
          ),
        );
    if (row == null) await _trim();
    return promote;
  });

  Future<void> _trim() async {
    final count = _db.learnedRecipes.host.count();
    final total = await (_db.selectOnly(
      _db.learnedRecipes,
    )..addColumns([count])).map((row) => row.read(count)).getSingle();
    final extra = (total ?? 0) - maxHosts;
    if (extra <= 0) return;
    final oldest =
        await (_db.select(_db.learnedRecipes)
              ..orderBy([(row) => OrderingTerm.asc(row.updatedAt)])
              ..limit(extra))
            .get();
    await (_db.delete(_db.learnedRecipes)
          ..where((row) => row.host.isIn([for (final row in oldest) row.host])))
        .go();
  }

  Future<void> remove(String host) => (_db.delete(
    _db.learnedRecipes,
  )..where((row) => row.host.equals(host))).go();

  Future<void> clear() => _db.delete(_db.learnedRecipes).go();
}

@Riverpod(keepAlive: true)
LearnedRecipeRepository learnedRecipeRepository(Ref ref) =>
    LearnedRecipeRepository(ref.watch(appDatabaseProvider));

final learnedRecipesProvider = StreamProvider<List<LearnedRecipeRow>>(
  (ref) => ref.watch(learnedRecipeRepositoryProvider).watchAll(),
);
