import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'bridge/engine_message.dart';
import 'bridge/protocol.dart';
import 'dev_tools/dev_overlay_setting.dart';
import 'engine_results.dart';
import 'tab_engine.dart';

part 'tab_engines.g.dart';

/// One [TabEngine] per tab, kept for the tab's lifetime so its credentials
/// match the scripts already injected into its (kept-alive) WebView.
class TabEngines {
  TabEngines({required this.onMessage, required this.devOverlayEnabled});

  final void Function(String tabId, EngineMessage message) onMessage;
  final bool Function() devOverlayEnabled;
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
    if (message is EngineReady && controller != null && devOverlayEnabled()) {
      engineFor(tabId).setDevOverlay(controller, enabled: true);
    }
  }

  /// Sends [command] to the engine in [tabId]'s page. False when the tab
  /// has no WebView.
  Future<bool> sendCommand(String tabId, EngineCommand command) async {
    final controller = _controllers[tabId];
    if (controller == null) return false;
    await engineFor(tabId).send(controller, command);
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
  final engines = TabEngines(
    onMessage: (tabId, message) =>
        ref.read(engineResultsProvider.notifier).onMessage(tabId, message),
    devOverlayEnabled: () => ref.read(devOverlayEnabledProvider),
  );
  ref.listen(
    devOverlayEnabledProvider,
    (_, enabled) => engines.setDevOverlayEverywhere(enabled: enabled),
  );
  return engines;
}
