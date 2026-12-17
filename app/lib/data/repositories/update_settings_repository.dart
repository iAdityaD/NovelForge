import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

/// Choices for checking library titles for new chapters (More → Updates).
typedef UpdateSettings = ({
  bool automatic,
  int intervalHours,
  bool wifiOnly,
  bool notify,
  bool skipFinished,
});

const UpdateSettings defaultUpdateSettings = (
  automatic: true,
  intervalHours: 12,
  wifiOnly: true,
  notify: true,
  skipFinished: true,
);

/// Stored as key/value text in `app_settings`.
class UpdateSettingsRepository {
  UpdateSettingsRepository(this._db);

  final AppDatabase _db;

  static const intervals = [6, 12, 24, 48];
  static const _prefix = 'updates.';

  Stream<UpdateSettings> watch() =>
      (_db.select(
        _db.appSettings,
      )..where((row) => row.key.like('$_prefix%'))).watch().map((rows) {
        final values = {for (final row in rows) row.key: row.value};
        bool flag(String name, bool fallback) =>
            switch (values['$_prefix$name']) {
              'true' => true,
              'false' => false,
              _ => fallback,
            };
        final hours = int.tryParse(values['${_prefix}interval'] ?? '');
        return (
          automatic: flag('automatic', defaultUpdateSettings.automatic),
          intervalHours: intervals.contains(hours)
              ? hours!
              : defaultUpdateSettings.intervalHours,
          wifiOnly: flag('wifi_only', defaultUpdateSettings.wifiOnly),
          notify: flag('notify', defaultUpdateSettings.notify),
          skipFinished: flag(
            'skip_finished',
            defaultUpdateSettings.skipFinished,
          ),
        );
      });

  Future<void> _set(String name, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: '$_prefix$name', value: value),
      );

  Future<void> setAutomatic({required bool enabled}) =>
      _set('automatic', '$enabled');
  Future<void> setInterval(int hours) => _set('interval', '$hours');
  Future<void> setWifiOnly({required bool enabled}) =>
      _set('wifi_only', '$enabled');
  Future<void> setNotify({required bool enabled}) => _set('notify', '$enabled');
  Future<void> setSkipFinished({required bool enabled}) =>
      _set('skip_finished', '$enabled');
}

final updateSettingsRepositoryProvider = Provider<UpdateSettingsRepository>(
  (ref) => UpdateSettingsRepository(ref.watch(appDatabaseProvider)),
);

final updateSettingsProvider = StreamProvider<UpdateSettings>(
  (ref) => ref.watch(updateSettingsRepositoryProvider).watch(),
);
