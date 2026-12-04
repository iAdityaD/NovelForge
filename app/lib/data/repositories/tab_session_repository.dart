import 'package:drift/drift.dart';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'tab_session_repository.g.dart';

/// Saves and restores the open normal tabs.
class TabSessionRepository {
  TabSessionRepository(this._db);

  final AppDatabase _db;

  /// Saved tabs in position order.
  Future<List<SessionTab>> load() => (_db.select(
    _db.sessionTabs,
  )..orderBy([(tab) => OrderingTerm(expression: tab.position)])).get();

  /// Replaces the saved session with [tabs].
  Future<void> save(List<SessionTab> tabs) async {
    await _db.transaction(() async {
      await _db.delete(_db.sessionTabs).go();
      await _db.batch((batch) => batch.insertAll(_db.sessionTabs, tabs));
    });
  }
}

@Riverpod(keepAlive: true)
TabSessionRepository tabSessionRepository(Ref ref) =>
    TabSessionRepository(ref.watch(appDatabaseProvider));
