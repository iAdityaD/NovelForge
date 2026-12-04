import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/db/database_provider.dart';
import 'package:novelforge/features/browser/state/web_views_enabled.dart';

/// In-memory database whose streams close synchronously, so widget tests
/// don't end with pending timers.
AppDatabase createTestDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

/// Overrides every app test needs: a fresh database and no native WebView.
List<Override> testOverrides({AppDatabase? database}) => [
  appDatabaseProvider.overrideWith((ref) {
    final db = database ?? createTestDatabase();
    ref.onDispose(db.close);
    return db;
  }),
  webViewsEnabledProvider.overrideWithValue(false),
];
