import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/history_repository.dart';

/// A page shown in the home page's "Recently visited" list.
typedef RecentSite = ({
  String url,
  String title,
  String host,
  DateTime visitedAt,
});

/// Most recently visited sites, one per host, for the start page.
// Written by hand like the other Drift-backed streams (DECISIONS.md D10).
final recentSitesProvider = StreamProvider.autoDispose<List<RecentSite>>((ref) {
  return ref.watch(historyRepositoryProvider).watch(limit: 120).map((entries) {
    final seen = <String>{};
    final sites = <RecentSite>[];
    for (final entry in entries) {
      final host = displayHost(entry.url);
      if (host.isEmpty || !seen.add(host)) continue;
      sites.add((
        url: entry.url,
        title: entry.title,
        host: host,
        visitedAt: entry.visitedAt,
      ));
      if (sites.length == 5) break;
    }
    return sites;
  });
});
