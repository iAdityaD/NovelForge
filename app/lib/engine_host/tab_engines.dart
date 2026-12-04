import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/repositories/site_rule_repository.dart';
import 'bridge/engine_message.dart';
import 'bridge/engine_models.dart';
import 'bridge/protocol.dart';
import 'dev_tools/dev_overlay_setting.dart';
import 'engine_results.dart';
import 'tab_engine.dart';

part 'tab_engines.g.dart';

/// One [TabEngine] per tab, kept for the tab's lifetime so its credentials
/// match the scripts already injected into its (kept-alive) WebView.
class TabEngines {
  TabEngines({
    required this.onMessage,
    required this.devOverlayEnabled,
    this.ruleFor,
  });

  final void Function(String tabId, EngineMessage message) onMessage;
  final bool Function() devOverlayEnabled;

  /// The site rule for a page (`setRule` argument), or null (v5).
  final Future<Map<String, String>?> Function(String url)? ruleFor;
  final Map<String, TabEngine> _engines = {};
  final Map<String, InAppWebViewController> _controllers = {};

  TabEngine engineFor(String tabId) => _engines.putIfAbsent(
    tabId,
    () => TabEngine(onMessage: (message) => _handle(tabId, message)),
  );

  void attach(String tabId, InAppWebViewController controller) {
    _controllers[tabId] = controller;
    engineFor(tabId).attach(controller);
  }

  void _handle(String tabId, EngineMessage message) {
    onMessage(tabId, message);
    // A freshly booted page starts without the overlay; turn it on if asked.
    final controller = _controllers[tabId];
    if (message is! EngineReady || controller == null) return;
    if (devOverlayEnabled()) {
      engineFor(tabId).setDevOverlay(controller, enabled: true);
    }
    final lookup = ruleFor;
    if (lookup != null) unawaited(_sendRule(tabId, message.url, lookup));
  }

  Future<void> _sendRule(
    String tabId,
    String url,
    Future<Map<String, String>?> Function(String url) lookup,
  ) async {
    final rule = await lookup(url);
    if (rule != null) await sendCommand(tabId, EngineCommand.setRule, rule);
  }

  /// Sends [command] to the engine in [tabId]'s page. False when the tab
  /// has no WebView.
  Future<bool> sendCommand(
    String tabId,
    EngineCommand command, [
    Object? argument,
  ]) async {
    final controller = _controllers[tabId];
    if (controller == null) return false;
    await engineFor(tabId).send(controller, command, argument);
    return true;
  }

  void setDevOverlayEverywhere({required bool enabled}) {
    for (final MapEntry(key: tabId, value: controller)
        in _controllers.entries) {
      engineFor(tabId).setDevOverlay(controller, enabled: enabled);
    }
  }

  void release(String tabId) {
    _engines.remove(tabId);
    _controllers.remove(tabId);
  }
}

@Riverpod(keepAlive: true)
TabEngines tabEngines(Ref ref) {
  final rules = ref.read(siteRuleRepositoryProvider);
  final engines = TabEngines(
    onMessage: (tabId, message) {
      ref.read(engineResultsProvider.notifier).onMessage(tabId, message);
      // Flag a rule that stopped matching (or matches again) for the list.
      if (message is PageAnalyzed && message.analysis.rule != null) {
        unawaited(
          rules.setStale(
            message.analysis.url,
            stale: message.analysis.rule == RuleState.stale,
          ),
        );
      }
    },
    devOverlayEnabled: () => ref.read(devOverlayEnabledProvider),
    ruleFor: (url) async =>
        SiteRuleRepository.wireRule(await rules.ruleFor(url)),
  );
  ref.listen(
    devOverlayEnabledProvider,
    (_, enabled) => engines.setDevOverlayEverywhere(enabled: enabled),
  );
  return engines;
}
