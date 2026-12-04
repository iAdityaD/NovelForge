import 'dart:async';
import 'dart:isolate';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/repositories/ad_block_repository.dart';
import 'filter_download.dart';
import 'filter_set.dart';
import 'resource_type.dart';
import 'site_domain.dart';

part 'ad_blocker.g.dart';

/// Lists are checked for a newer copy at most this often.
const Duration filterUpdateInterval = Duration(days: 7);

/// The compiled lists and whether they are being refreshed.
class AdBlockerState {
  const AdBlockerState({
    required this.filters,
    this.loaded = false,
    this.updating = false,
    this.lastError,
  });

  final FilterSet filters;

  /// The stored lists have been compiled (they may be empty).
  final bool loaded;
  final bool updating;
  final String? lastError;

  AdBlockerState copyWith({
    FilterSet? filters,
    bool? loaded,
    bool? updating,
    String? lastError,
    bool clearError = false,
  }) => AdBlockerState(
    filters: filters ?? this.filters,
    loaded: loaded ?? this.loaded,
    updating: updating ?? this.updating,
    lastError: clearError ? null : lastError ?? this.lastError,
  );
}

/// Compiles the stored filter lists off the main isolate and keeps them
/// fresh. Matching itself is synchronous and cheap (well under 0.1 ms).
@Riverpod(keepAlive: true)
class AdBlocker extends _$AdBlocker {
  bool _started = false;
  final _cssCache = <String, String>{};
  String? _genericCss;

  @override
  AdBlockerState build() => AdBlockerState(filters: FilterSet.empty());

  FilterSet get filters => state.filters;

  /// Loads the stored lists, then downloads any that are missing or due.
  /// Safe to call more than once.
  Future<void> start({DateTime? now}) async {
    if (_started) return;
    _started = true;
    await reload();
    await updateLists(now: now);
  }

  /// Recompiles from what is stored.
  Future<void> reload() async {
    final contents = await ref
        .read(adBlockRepositoryProvider)
        .enabledContents();
    final filters = contents.isEmpty
        ? FilterSet.empty()
        : await Isolate.run(() => FilterSet.parse(contents));
    if (!ref.mounted) return;
    _cssCache.clear();
    _genericCss = null;
    state = state.copyWith(filters: filters, loaded: true);
  }

  /// Downloads lists that are enabled and missing or older than
  /// [filterUpdateInterval] (all of them with [force]).
  Future<void> updateLists({bool force = false, DateTime? now}) async {
    if (state.updating) return;
    state = state.copyWith(updating: true, clearError: true);
    final repository = ref.read(adBlockRepositoryProvider);
    final download = ref.read(filterDownloaderProvider);
    final current = now ?? DateTime.now();
    var changed = false;
    String? error;
    final lists = await repository.watchLists().first;
    for (final list in lists) {
      if (!list.enabled) continue;
      final checked = list.checkedAt;
      final due =
          force ||
          !list.downloaded ||
          checked == null ||
          current.difference(checked) >= filterUpdateInterval;
      if (!due) continue;
      final stored = await repository.find(list.source.id);
      try {
        final result = await download(
          Uri.parse(list.source.url),
          etag: stored?.content == null ? null : stored?.etag,
          lastModified: stored?.content == null ? null : stored?.lastModified,
        );
        switch (result) {
          case FilterNotModified():
            await repository.markChecked(list.source.id);
          case FilterDownloaded(
            :final content,
            :final etag,
            :final lastModified,
          ):
            await repository.saveContent(
              list.source.id,
              content: content,
              etag: etag,
              lastModified: lastModified,
            );
            changed = true;
        }
      } on FilterDownloadException catch (failure) {
        error = '${list.source.name}: ${failure.message}';
      }
      if (!ref.mounted) return;
    }
    if (changed) await reload();
    if (!ref.mounted) return;
    state = state.copyWith(updating: false, lastError: error);
  }

  /// The rule that blocks a sub-request, or null. [chapterImageHosts] are
  /// hosts the engine found chapter pages on: never blocked.
  BlockMatch? matchRequest({
    required Uri url,
    required Uri page,
    String? accept,
    Set<String> chapterImageHosts = const {},
  }) {
    final filters = state.filters;
    if (filters.isEmpty) return null;
    if (!const {'http', 'https', 'ws', 'wss'}.contains(url.scheme)) {
      return null;
    }
    final host = url.host.toLowerCase();
    final pageHost = page.host.toLowerCase();
    if (host.isEmpty || pageHost.isEmpty) return null;
    if (chapterImageHosts.contains(host)) return null;
    if (filters.allowsPage(pageHost)) return null;
    final types = requestTypes(url: url, accept: accept);
    final mayBePage =
        types.contains(ResourceType.image) ||
        types.contains(ResourceType.xmlhttprequest);
    // The site's own images and data requests are never blocked: chapter
    // pages and chapter-loading APIs come from there (CLAUDE.md rule 3).
    if (mayBePage && !isThirdParty(host, pageHost)) return null;
    return filters.matchRequest(
      url: url,
      types: types,
      pageHost: pageHost,
      hostRulesOnly: types.contains(ResourceType.image),
    );
  }

  /// Hiding CSS for a page on [host]; empty when there is nothing to hide.
  String cosmeticCss(String host) {
    final key = host.toLowerCase();
    final cached = _cssCache.remove(key);
    if (cached != null) return _cssCache[key] = cached;
    final filters = state.filters;
    if (filters.isEmpty || filters.allowsPage(key)) return '';
    final rules = filters.cosmeticFor(key);
    final generic = !rules.useGeneric
        ? ''
        : rules.genericExceptions.isEmpty
        ? _genericCss ??= hidingCss(filters.genericSelectors)
        : hidingCss(
            filters.genericSelectors.where(
              (selector) => !rules.genericExceptions.contains(selector),
            ),
          );
    final css = '$generic${hidingCss(rules.siteSelectors)}';
    _cssCache[key] = css;
    if (_cssCache.length > 8) _cssCache.remove(_cssCache.keys.first);
    return css;
  }
}
