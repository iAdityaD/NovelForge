import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'navigation_guard.dart';
import 'resource_type.dart';

part 'blocked_log.g.dart';

/// One request the ad-blocker stopped.
class BlockedRequest {
  const BlockedRequest({
    required this.url,
    required this.type,
    required this.rule,
  });

  final Uri url;
  final ResourceType type;

  /// The filter-list rule that matched.
  final String rule;
}

/// A redirect or new window the browser stopped.
class BlockedNavigation {
  const BlockedNavigation({
    required this.from,
    required this.to,
    required this.reason,
    required this.isPopup,
  });

  final Uri from;
  final Uri to;
  final NavigationBlockReason reason;
  final bool isPopup;
}

/// What was blocked on one tab's current page.
class TabBlockLog {
  const TabBlockLog({
    this.pageUrl = '',
    this.requests = const [],
    this.navigations = const [],
    this.requestCount = 0,
  });

  final String pageUrl;

  /// The most recent [maxEntries] requests, oldest first.
  final List<BlockedRequest> requests;
  final List<BlockedNavigation> navigations;

  /// Every blocked request on the page, including ones no longer listed.
  final int requestCount;

  static const int maxEntries = 300;

  int get total => requestCount + navigations.length;
}

/// Blocked requests and navigations per tab. Requests arrive in bursts
/// while a page loads, so they are batched before listeners rebuild.
@Riverpod(keepAlive: true)
class BlockedLog extends _$BlockedLog {
  final Map<String, List<BlockedRequest>> _pending = {};
  Timer? _flush;

  @override
  Map<String, TabBlockLog> build() {
    ref.onDispose(() => _flush?.cancel());
    return const {};
  }

  /// A new page started loading in [tabId]: start a fresh log.
  void onPageStarted(String tabId, String url) {
    _pending.remove(tabId);
    final current = state[tabId];
    if (current != null && current.pageUrl == url && current.total == 0) {
      return;
    }
    state = {...state, tabId: TabBlockLog(pageUrl: url)};
  }

  void addRequest(String tabId, BlockedRequest request) {
    (_pending[tabId] ??= []).add(request);
    _flush ??= Timer(const Duration(milliseconds: 400), flush);
  }

  void addNavigation(String tabId, BlockedNavigation navigation) {
    flush();
    final current = state[tabId] ?? const TabBlockLog();
    state = {
      ...state,
      tabId: TabBlockLog(
        pageUrl: current.pageUrl,
        requests: current.requests,
        requestCount: current.requestCount,
        navigations: [...current.navigations, navigation],
      ),
    };
  }

  /// Applies batched requests now.
  void flush() {
    _flush?.cancel();
    _flush = null;
    if (_pending.isEmpty) return;
    final next = {...state};
    _pending.forEach((tabId, added) {
      final current = next[tabId] ?? const TabBlockLog();
      final all = [...current.requests, ...added];
      next[tabId] = TabBlockLog(
        pageUrl: current.pageUrl,
        requests: all.length > TabBlockLog.maxEntries
            ? all.sublist(all.length - TabBlockLog.maxEntries)
            : all,
        navigations: current.navigations,
        requestCount: current.requestCount + added.length,
      );
    });
    _pending.clear();
    state = next;
  }

  void removeTab(String tabId) {
    _pending.remove(tabId);
    if (!state.containsKey(tabId)) return;
    state = {...state}..remove(tabId);
  }
}
