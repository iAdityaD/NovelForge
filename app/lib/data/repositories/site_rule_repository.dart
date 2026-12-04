import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/url/address_input.dart';
import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'site_rule_repository.g.dart';

/// The selectors of one site rule. At least one is set in a saved rule.
typedef SiteRuleSelectors = ({String? content, String? next, String? prev});

/// What the engine reported before the user fixed the page; logged with
/// the fix in `corrections`.
typedef EngineVerdict = ({
  String kind,
  double confidence,
  int pageCount,
  String? next,
});

/// Site rules from "Fix this page" (ENGINE.md §7), one per host, and the
/// log of corrections. Hosts are keyed without `www.`.
class SiteRuleRepository {
  SiteRuleRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  static String hostOf(String url) => displayHost(url).toLowerCase();

  /// The rule as the engine's `setRule` command takes it, or null.
  static Map<String, String>? wireRule(SiteRuleRow? row) {
    if (row == null) return null;
    final rule = {
      if (row.content != null) 'content': row.content!,
      if (row.next != null) 'next': row.next!,
      if (row.prev != null) 'prev': row.prev!,
    };
    return rule.isEmpty ? null : rule;
  }

  Future<SiteRuleRow?> ruleFor(String url) => (_db.select(
    _db.siteRules,
  )..where((row) => row.host.equals(hostOf(url)))).getSingleOrNull();

  Stream<List<SiteRuleRow>> watchAll() => (_db.select(
    _db.siteRules,
  )..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])).watch();

  Stream<SiteRuleRow?> watchHost(String host) => (_db.select(
    _db.siteRules,
  )..where((row) => row.host.equals(host))).watchSingleOrNull();

  /// Saves the rule for [url]'s host and, unless [verdict] is null (private
  /// tabs), logs the correction. Returns the rule it replaced, for Undo.
  Future<SiteRuleRow?> save(
    String url,
    SiteRuleSelectors rule, {
    EngineVerdict? verdict,
    int rulePageCount = 0,
  }) => _db.transaction(() async {
    final host = hostOf(url);
    final previous = await (_db.select(
      _db.siteRules,
    )..where((row) => row.host.equals(host))).getSingleOrNull();
    final now = _now();
    await _db
        .into(_db.siteRules)
        .insertOnConflictUpdate(
          SiteRulesCompanion.insert(
            host: host,
            content: Value(rule.content),
            next: Value(rule.next),
            prev: Value(rule.prev),
            stale: const Value(false),
            createdAt: previous?.createdAt ?? now,
            updatedAt: now,
          ),
        );
    if (verdict != null) {
      await _db
          .into(_db.corrections)
          .insert(
            CorrectionsCompanion.insert(
              host: host,
              url: url,
              createdAt: now,
              engineKind: verdict.kind,
              engineConfidence: verdict.confidence,
              enginePageCount: verdict.pageCount,
              engineNext: Value(verdict.next),
              rule: jsonEncode({
                'content': ?rule.content,
                'next': ?rule.next,
                'prev': ?rule.prev,
              }),
              rulePageCount: rulePageCount,
            ),
          );
    }
    return previous;
  });

  /// Puts back a rule removed or replaced earlier (Undo).
  Future<void> restore(SiteRuleRow row) =>
      _db.into(_db.siteRules).insertOnConflictUpdate(row.toCompanion(false));

  Future<SiteRuleRow?> delete(String host) => _db.transaction(() async {
    final row = await (_db.select(
      _db.siteRules,
    )..where((rule) => rule.host.equals(host))).getSingleOrNull();
    if (row != null) {
      await (_db.delete(
        _db.siteRules,
      )..where((rule) => rule.host.equals(host))).go();
    }
    return row;
  });

  /// Records whether the rule still matched on [url]; writes only on change.
  Future<void> setStale(String url, {required bool stale}) =>
      (_db.update(_db.siteRules)..where(
            (row) => row.host.equals(hostOf(url)) & row.stale.equals(!stale),
          ))
          .write(SiteRulesCompanion(stale: Value(stale)));

  Future<int> correctionCount() async {
    final count = _db.corrections.id.count();
    final query = _db.selectOnly(_db.corrections)..addColumns([count]);
    return (await query.getSingle()).read(count) ?? 0;
  }
}

@Riverpod(keepAlive: true)
SiteRuleRepository siteRuleRepository(Ref ref) =>
    SiteRuleRepository(ref.watch(appDatabaseProvider));

// Written by hand like the other Drift-backed streams (DECISIONS.md D10).

/// Every site rule, newest first.
final siteRulesProvider = StreamProvider<List<SiteRuleRow>>(
  (ref) => ref.watch(siteRuleRepositoryProvider).watchAll(),
);

/// The rule for one host (without `www.`), or null.
final siteRuleForHostProvider = StreamProvider.autoDispose
    .family<SiteRuleRow?, String>(
      (ref, host) => ref.watch(siteRuleRepositoryProvider).watchHost(host),
    );
