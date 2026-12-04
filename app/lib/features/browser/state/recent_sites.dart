import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/history_repository.dart';

/// A site shown in the start page's "Jump back in" row.
typedef RecentSite = ({String url, String title, String host});

/// Most recently visited sites, one per host, for the start page.
// Written by hand like the other Drift-backed streams (DECISIONS.md D10).
final recentSitesProvider = StreamProvider.autoDispose<List<RecentSite>>((ref) {
  return ref.watch(historyRepositoryProvider).watch(limit: 120).map((entries) {
    final seen = <String>{};
    final sites = <RecentSite>[];
    for (final entry in entries) {
      final host = displayHost(entry.url);
      if (host.isEmpty || !seen.add(host)) continue;
      sites.add((url: entry.url, title: entry.title, host: host));
      if (sites.length == 8) break;
    }
    return sites;
  });
});
