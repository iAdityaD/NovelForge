import 'dart:async';
import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/url/address_input.dart';
import '../../../data/db/app_database.dart';
import '../../../data/repositories/history_repository.dart';
import '../../../data/repositories/tab_session_repository.dart';
import 'browser_tab.dart';

part 'tabs_controller.g.dart';

/// Owns the list of tabs: open, close, switch, and page updates reported by
/// the WebViews. Normal tabs are saved for session restore; private tabs
/// never touch storage.
@Riverpod(keepAlive: true)
class TabsController extends _$TabsController {
  final Random _random = Random.secure();
  Timer? _saveTimer;
  bool _restored = false;

  @override
  TabsState build() {
    ref.onDispose(() => _saveTimer?.cancel());
    return const TabsState();
  }

  HistoryRepository get _history => ref.read(historyRepositoryProvider);
  TabSessionRepository get _session => ref.read(tabSessionRepositoryProvider);

  /// Restores saved tabs once per app run. Opens a start page if none.
  Future<void> restoreSession() async {
    if (_restored) return;
    _restored = true;
    final saved = await _session.load();
    if (!ref.mounted) return;
    if (saved.isEmpty) {
      if (state.tabs.isEmpty) openTab();
      return;
    }
    final restored = [
      for (final tab in saved)
        BrowserTab(
          id: tab.id,
          url: tab.url,
          title: tab.title,
          desktopMode: tab.desktopMode,
        ),
    ];
    final active = saved
        .where((tab) => tab.isActive)
        .map((tab) => tab.id)
        .firstOrNull;
    state = state.copyWith(
      tabs: [...restored, ...state.tabs],
      activeTabId: state.activeTabId ?? active ?? restored.last.id,
    );
  }

  /// Opens a tab and makes it active unless [activate] is false.
  /// Returns the new tab's id.
  String openTab({
    String url = '',
    bool isPrivate = false,
    bool activate = true,
  }) {
    final tab = BrowserTab(id: _newId(), url: url, isPrivate: isPrivate);
    final activeIndex = state.tabs.indexWhere((t) => t.id == state.activeTabId);
    // New tabs go right after the current one, like most browsers.
    final insertAt = activeIndex < 0 ? state.tabs.length : activeIndex + 1;
    final tabs = [...state.tabs]..insert(insertAt, tab);
    state = state.copyWith(
      tabs: tabs,
      activeTabId: activate ? tab.id : state.activeTabId,
    );
    _scheduleSave();
    return tab.id;
  }

  void selectTab(String id) {
    if (state.tabs.any((tab) => tab.id == id)) {
      state = state.copyWith(activeTabId: id);
      _scheduleSave();
    }
  }

  /// Closes a tab. When the last tab closes, a fresh start page opens.
  ClosedTab? closeTab(String id) {
    final index = state.tabs.indexWhere((tab) => tab.id == id);
    if (index < 0) return null;
    final closing = state.tabs[index];
    final wasActive = state.activeTabId == id;
    final tabs = [...state.tabs]..removeAt(index);

    String? activeId = state.activeTabId;
    if (wasActive) {
      // Prefer a neighbour of the same kind (private stays private).
      final sameKind = tabs
          .where((tab) => tab.isPrivate == closing.isPrivate)
          .toList();
      final pool = sameKind.isNotEmpty ? sameKind : tabs;
      activeId = pool.isEmpty ? null : pool[min(index, pool.length - 1)].id;
    }
    state = state.copyWith(tabs: tabs, activeTabId: activeId);
    if (tabs.isEmpty) openTab();
    _scheduleSave();
    return ClosedTab(tab: closing, index: index, wasActive: wasActive);
  }

  /// Puts a closed tab back where it was.
  void restoreTab(ClosedTab closed) {
    final tabs = [...state.tabs];
    // Drop the automatic start page that replaced the last tab.
    if (tabs.length == 1 && tabs.single.isStartPage && !tabs.single.isLoading) {
      tabs.clear();
    }
    tabs.insert(min(closed.index, tabs.length), closed.tab);
    state = state.copyWith(
      tabs: tabs,
      activeTabId: closed.wasActive || tabs.length == 1
          ? closed.tab.id
          : state.activeTabId,
    );
    _scheduleSave();
  }

  /// Closes all normal or all private tabs. Returns them for Undo.
  List<ClosedTab> closeAll({required bool isPrivate}) {
    final closed = <ClosedTab>[
      for (var i = 0; i < state.tabs.length; i++)
        if (state.tabs[i].isPrivate == isPrivate)
          ClosedTab(
            tab: state.tabs[i],
            index: i,
            wasActive: state.tabs[i].id == state.activeTabId,
          ),
    ];
    if (closed.isEmpty) return closed;
    final remaining = [
      for (final tab in state.tabs)
        if (tab.isPrivate != isPrivate) tab,
    ];
    final activeStillOpen = remaining.any((tab) => tab.id == state.activeTabId);
    state = state.copyWith(
      tabs: remaining,
      activeTabId: activeStillOpen
          ? state.activeTabId
          : remaining.lastOrNull?.id,
    );
    if (remaining.isEmpty) openTab();
    _scheduleSave();
    return closed;
  }

  /// Puts back tabs removed by [closeAll].
  void restoreAll(List<ClosedTab> closed) {
    for (final tab in closed) {
      restoreTab(tab);
    }
  }

  /// Points a tab at a new URL (address bar, start page, link sheet).
  void navigate(String id, String url) {
    _update(id, (tab) => tab.copyWith(url: url, isLoading: true, progress: 0));
    _scheduleSave();
  }

  /// Shows the home page in this tab. The tab's WebView stays alive, so the
  /// next address loads into it.
  void goHome(String id) {
    _update(
      id,
      (tab) => tab.copyWith(
        url: '',
        title: '',
        isLoading: false,
        progress: 0,
        canGoBack: false,
        canGoForward: false,
      ),
    );
    _scheduleSave();
  }

  void setDesktopMode(String id, {required bool enabled}) {
    _update(id, (tab) => tab.copyWith(desktopMode: enabled));
    _scheduleSave();
  }

  // ---- Updates reported by the tab's WebView ----

  void onLoadStarted(String id, String url) {
    _update(id, (tab) => tab.copyWith(url: url, isLoading: true));
  }

  void onProgress(String id, double progress) {
    _update(id, (tab) => tab.copyWith(progress: progress.clamp(0, 1)));
  }

  void onTitleChanged(String id, String title) {
    final tab = _find(id);
    if (tab == null || tab.title == title) return;
    _update(id, (tab) => tab.copyWith(title: title));
    if (!tab.isPrivate && isRecordableUrl(tab.url)) {
      unawaited(_history.updateTitle(url: tab.url, title: title));
    }
    _scheduleSave();
  }

  /// Called when the page URL changes (load, redirect, SPA navigation).
  void onVisited(
    String id, {
    required String url,
    required String title,
    required bool canGoBack,
    required bool canGoForward,
  }) {
    final tab = _find(id);
    if (tab == null) return;
    _update(
      id,
      (tab) => tab.copyWith(
        url: url,
        title: title.isEmpty ? tab.title : title,
        canGoBack: canGoBack,
        canGoForward: canGoForward,
      ),
    );
    if (!tab.isPrivate && isRecordableUrl(url)) {
      unawaited(_history.recordVisit(url: url, title: title));
    }
    _scheduleSave();
  }

  void onLoadStopped(String id) {
    _update(id, (tab) => tab.copyWith(isLoading: false, progress: 1));
  }

  // ---- Helpers ----

  BrowserTab? _find(String id) {
    for (final tab in state.tabs) {
      if (tab.id == id) return tab;
    }
    return null;
  }

  void _update(String id, BrowserTab Function(BrowserTab tab) change) {
    var changed = false;
    final tabs = [
      for (final tab in state.tabs)
        if (tab.id == id) ...[change(tab)] else tab,
    ];
    for (var i = 0; i < tabs.length; i++) {
      if (tabs[i] != state.tabs[i]) {
        changed = true;
      }
    }
    if (changed) state = state.copyWith(tabs: tabs);
  }

  String _newId() =>
      List.generate(12, (_) => _random.nextInt(36).toRadixString(36)).join();

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(saveNow()),
    );
  }

  /// Writes the normal tabs to storage now.
  Future<void> saveNow() async {
    _saveTimer?.cancel();
    final normal = state.normalTabs;
    await _session.save([
      for (var i = 0; i < normal.length; i++)
        SessionTab(
          id: normal[i].id,
          url: normal[i].url,
          title: normal[i].title,
          position: i,
          desktopMode: normal[i].desktopMode,
          isActive: normal[i].id == state.activeTabId,
        ),
    ]);
  }
}
