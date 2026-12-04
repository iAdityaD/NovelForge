import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/history_repository.dart';

/// A site from history, offered when adding shortcuts.
typedef VisitedSite = ({String host, String url, int visits});

/// Sites from history, most visited first, one entry per host. The entry
/// URL is the site's root, so a shortcut opens the site, not one chapter.
// Written by hand like the other Drift-backed streams (DECISIONS.md D10).
final visitedSitesProvider = StreamProvider.autoDispose<List<VisitedSite>>((
  ref,
) {
  return ref.watch(historyRepositoryProvider).watch(limit: 1000).map((entries) {
    final visits = <String, int>{};
    final roots = <String, String>{};
    for (final entry in entries) {
      final uri = Uri.tryParse(entry.url);
      if (uri == null || uri.host.isEmpty) continue;
      final host = displayHost(entry.url);
      visits[host] = (visits[host] ?? 0) + 1;
      roots.putIfAbsent(host, () => '${uri.scheme}://${uri.host}/');
    }
    final sites = [
      for (final MapEntry(key: host, value: count) in visits.entries)
        (host: host, url: roots[host]!, visits: count),
    ]..sort((a, b) => b.visits.compareTo(a.visits));
    return sites;
  });
});

/// A readable name for a site from its registrable name:
/// "www.read-manga.com" gives "Read Manga".
String siteNameFromHost(String host) {
  final parts = host
      .toLowerCase()
      .split('.')
      .where((part) => part.isNotEmpty && part != 'www' && part != 'm')
      .toList();
  if (parts.isEmpty) return host;
  final name = parts.length >= 2 ? parts[parts.length - 2] : parts.first;
  return name
      .split(RegExp('[-_]+'))
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(' ');
}
