import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';

part 'site_icon_repository.g.dart';

/// Largest icon kept, in bytes. Favicons are tiny; anything bigger is not
/// worth storing.
const int maxSiteIconBytes = 64 * 1024;

/// PNG files start with these eight bytes.
const List<int> _pngSignature = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
];

/// Whether [bytes] look like a PNG within the size cap. Icons come from
/// pages, so they are checked before they are stored (CLAUDE.md rule 5).
bool isAcceptableIcon(Uint8List bytes) {
  if (bytes.length < _pngSignature.length || bytes.length > maxSiteIconBytes) {
    return false;
  }
  for (var i = 0; i < _pngSignature.length; i++) {
    if (bytes[i] != _pngSignature[i]) return false;
  }
  return true;
}

/// Site icons captured from the WebView, keyed by host.
class SiteIconRepository {
  SiteIconRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Stores [png] for [host]; ignores anything that is not an acceptable
  /// PNG. Returns whether it was stored.
  Future<bool> save(String host, Uint8List png) async {
    if (host.isEmpty || !isAcceptableIcon(png)) return false;
    await _db
        .into(_db.siteIcons)
        .insertOnConflictUpdate(
          SiteIconsCompanion.insert(host: host, png: png, updatedAt: _clock()),
        );
    return true;
  }

  /// Every stored icon by host.
  Stream<Map<String, Uint8List>> watchAll() => _db
      .select(_db.siteIcons)
      .watch()
      .map((rows) => {for (final row in rows) row.host: row.png});
}

@Riverpod(keepAlive: true)
SiteIconRepository siteIconRepository(Ref ref) =>
    SiteIconRepository(ref.watch(appDatabaseProvider));

/// Stored site icons by host, for shortcut tiles and site rows.
// Written by hand like the other Drift-backed streams (DECISIONS.md D10).
final siteIconsProvider = StreamProvider<Map<String, Uint8List>>(
  (ref) => ref.watch(siteIconRepositoryProvider).watchAll(),
);
