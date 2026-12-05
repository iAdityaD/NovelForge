import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'bridge/engine_message.dart';
import 'bridge/engine_models.dart';

part 'engine_results.freezed.dart';
part 'engine_results.g.dart';

/// What the engine has reported for one tab's current page.
@freezed
abstract class TabEngineState with _$TabEngineState {
  const factory TabEngineState({
    /// Page URL this state belongs to (main-frame navigations reset it).
    @Default('') String url,
    @Default(false) bool ready,
    String? engineVersion,
    PageAnalysis? analysis,
    String? lastError,

    /// The "Fix this page" picker's latest selection (v5).
    PickerResult? picker,
  }) = _TabEngineState;
}

/// Engine results for every tab, keyed by tab id.
@Riverpod(keepAlive: true)
class EngineResults extends _$EngineResults {
  @override
  Map<String, TabEngineState> build() => const {};

  /// A new main-frame page started loading: forget the old analysis.
  void onNavigationStarted(String tabId, String url) {
    state = {...state, tabId: TabEngineState(url: url)};
  }

  void onMessage(String tabId, EngineMessage message) {
    final current = state[tabId] ?? const TabEngineState();
    // Until this page's engine says READY, results are from the page we
    // just left (they can still arrive during a navigation).
    if (message is! EngineReady && !current.ready) return;
    final next = switch (message) {
      EngineReady(:final engineVersion, :final url) => TabEngineState(
        url: url,
        ready: true,
        engineVersion: engineVersion,
      ),
      PageAnalyzed(:final analysis) =>
        _isStale(current, analysis.url, analysis.seq)
            ? current
            : current.copyWith(url: analysis.url, analysis: analysis),
      ExtractionUpdated(
        :final url,
        :final seq,
        :final extraction,
        :final timingMs,
      ) =>
        current.analysis == null ||
                current.analysis!.url != url ||
                _isStale(current, url, seq)
            ? current
            : current.copyWith(
                analysis: current.analysis!.copyWith(
                  seq: seq,
                  extraction: extraction,
                  timingMs: timingMs,
                ),
              ),
      PickerResult() => current.copyWith(picker: message),
      // Only off-screen analysis asks for whole chapter lists.
      ChapterList() => current,
      EngineError(:final message, :final stage) => current.copyWith(
        lastError: '$stage: $message',
      ),
    };
    if (!identical(next, current)) state = {...state, tabId: next};
  }

  /// The picker closed: drop its last selection.
  void clearPicker(String tabId) {
    final current = state[tabId];
    if (current?.picker == null) return;
    state = {...state, tabId: current!.copyWith(picker: null)};
  }

  void forget(String tabId) {
    if (!state.containsKey(tabId)) return;
    state = {...state}..remove(tabId);
  }

  /// Messages can arrive out of order across a navigation; keep the newest.
  static bool _isStale(TabEngineState current, String url, int seq) {
    final analysis = current.analysis;
    return analysis != null && analysis.url == url && seq <= analysis.seq;
  }
}
