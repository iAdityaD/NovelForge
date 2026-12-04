import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

/// A filter list the app can download. Lists are fetched from their
/// publishers, never bundled (DECISIONS.md D19).
class FilterListSource {
  const FilterListSource({
    required this.id,
    required this.name,
    required this.description,
    required this.url,
  });

  final String id;
  final String name;
  final String description;
  final String url;
}

const List<FilterListSource> filterListSources = [
  FilterListSource(
    id: 'easylist',
    name: 'EasyList',
    description: 'Ads',
    url: 'https://easylist.to/easylist/easylist.txt',
  ),
  FilterListSource(
    id: 'easyprivacy',
    name: 'EasyPrivacy',
    description: 'Trackers',
    url: 'https://easylist.to/easylist/easyprivacy.txt',
  ),
];

/// State of one list without its text.
typedef FilterListStatus = ({
  FilterListSource source,
  bool enabled,
  bool downloaded,
  DateTime? updatedAt,
  DateTime? checkedAt,
});

/// Filter lists and the user's redirect choices.
class AdBlockRepository {
  AdBlockRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Every known list, with what is stored for it.
  Stream<List<FilterListStatus>> watchLists() {
    final query = _db.selectOnly(_db.filterLists)
      ..addColumns([
        _db.filterLists.id,
        _db.filterLists.enabled,
        _db.filterLists.updatedAt,
        _db.filterLists.checkedAt,
        _db.filterLists.content.isNotNull(),
      ]);
    return query.watch().map((rows) {
      final byId = {for (final row in rows) row.read(_db.filterLists.id)!: row};
      return [
        for (final source in filterListSources)
          (
            source: source,
            enabled: byId[source.id]?.read(_db.filterLists.enabled) ?? true,
            downloaded:
                byId[source.id]?.read(_db.filterLists.content.isNotNull()) ??
                false,
            updatedAt: byId[source.id]?.read(_db.filterLists.updatedAt),
            checkedAt: byId[source.id]?.read(_db.filterLists.checkedAt),
          ),
      ];
    });
  }

  Future<FilterListRow?> find(String id) => (_db.select(
    _db.filterLists,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  /// The text of every enabled, downloaded list.
  Future<List<String>> enabledContents() async {
    final rows = await (_db.select(
      _db.filterLists,
    )..where((row) => row.enabled & row.content.isNotNull())).get();
    final known = {for (final source in filterListSources) source.id};
    return [
      for (final row in rows)
        if (known.contains(row.id)) row.content!,
    ];
  }

  Future<void> setEnabled(String id, {required bool enabled}) => _db
      .into(_db.filterLists)
      .insert(
        FilterListsCompanion.insert(id: id, enabled: Value(enabled)),
        onConflict: DoUpdate(
          (_) => FilterListsCompanion(enabled: Value(enabled)),
        ),
      );

  /// Stores a new copy of a list.
  Future<void> saveContent(
    String id, {
    required String content,
    String? etag,
    String? lastModified,
  }) {
    final now = _clock();
    final values = FilterListsCompanion(
      content: Value(content),
      updatedAt: Value(now),
      checkedAt: Value(now),
      etag: Value(etag),
      lastModified: Value(lastModified),
    );
    return _db
        .into(_db.filterLists)
        .insert(
          values.copyWith(id: Value(id)),
          onConflict: DoUpdate((_) => values),
        );
  }

  /// Records that the server had nothing newer.
  Future<void> markChecked(String id) {
    final values = FilterListsCompanion(checkedAt: Value(_clock()));
    return _db
        .into(_db.filterLists)
        .insert(
          values.copyWith(id: Value(id)),
          onConflict: DoUpdate((_) => values),
        );
  }

  Stream<List<RedirectRule>> watchRedirectRules() =>
      (_db.select(_db.redirectRules)..orderBy([
            (row) => OrderingTerm.asc(row.fromHost),
            (row) => OrderingTerm.asc(row.toHost),
          ]))
          .watch();

  Future<List<RedirectRule>> redirectRules() =>
      _db.select(_db.redirectRules).get();

  Future<void> setRedirectRule(
    String fromHost,
    String toHost, {
    required bool allow,
  }) => _db
      .into(_db.redirectRules)
      .insertOnConflictUpdate(
        RedirectRulesCompanion.insert(
          fromHost: fromHost,
          toHost: toHost,
          allow: allow,
          createdAt: _clock(),
        ),
      );

  Future<void> removeRedirectRule(String fromHost, String toHost) =>
      (_db.delete(_db.redirectRules)..where(
            (row) => row.fromHost.equals(fromHost) & row.toHost.equals(toHost),
          ))
          .go();
}

final adBlockRepositoryProvider = Provider<AdBlockRepository>(
  (ref) => AdBlockRepository(ref.watch(appDatabaseProvider)),
);

/// Known filter lists and their state.
final filterListsProvider = StreamProvider<List<FilterListStatus>>(
  (ref) => ref.watch(adBlockRepositoryProvider).watchLists(),
);

/// The user's redirect and new-window choices.
final redirectRulesProvider = StreamProvider<List<RedirectRule>>(
  (ref) => ref.watch(adBlockRepositoryProvider).watchRedirectRules(),
);
