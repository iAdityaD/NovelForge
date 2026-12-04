import 'package:freezed_annotation/freezed_annotation.dart';

part 'browser_tab.freezed.dart';

/// One browser tab. An empty [url] means the new-tab start page.
@freezed
abstract class BrowserTab with _$BrowserTab {
  const factory BrowserTab({
    required String id,
    @Default('') String url,
    @Default('') String title,
    @Default(false) bool isPrivate,
    @Default(false) bool desktopMode,
    @Default(false) bool isLoading,

    /// Load progress from 0 to 1.
    @Default(0) double progress,
    @Default(false) bool canGoBack,
    @Default(false) bool canGoForward,
  }) = _BrowserTab;

  const BrowserTab._();

  bool get isStartPage => url.isEmpty;
}

/// All open tabs plus which one is shown.
@freezed
abstract class TabsState with _$TabsState {
  const factory TabsState({
    @Default(<BrowserTab>[]) List<BrowserTab> tabs,
    String? activeTabId,
  }) = _TabsState;

  const TabsState._();

  BrowserTab? get activeTab {
    for (final tab in tabs) {
      if (tab.id == activeTabId) return tab;
    }
    return null;
  }

  List<BrowserTab> get normalTabs => [
    for (final tab in tabs)
      if (!tab.isPrivate) tab,
  ];

  List<BrowserTab> get privateTabs => [
    for (final tab in tabs)
      if (tab.isPrivate) tab,
  ];
}

/// A closed tab and where it was, so the close can be undone.
class ClosedTab {
  const ClosedTab({
    required this.tab,
    required this.index,
    required this.wasActive,
  });

  final BrowserTab tab;
  final int index;
  final bool wasActive;
}
