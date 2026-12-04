import 'dart:async';
import 'dart:collection';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'bridge/engine_message.dart';
import 'bridge/protocol.dart';
import 'engine_script.dart';

/// Connects one tab's WebView to the engine: the document-start script, the
/// message handler and the app → engine commands. The browser feature uses
/// this instead of touching JavaScript itself (ARCHITECTURE.md, modules).
class TabEngine {
  TabEngine({required this.onMessage, EngineCredentials? credentials})
    : credentials = credentials ?? EngineCredentials.generate();

  final EngineCredentials credentials;
  final void Function(EngineMessage message) onMessage;

  /// Scripts to pass as `initialUserScripts`: config + bundle at document
  /// start, main frame only. Empty when the bundle is not available.
  UnmodifiableListView<UserScript> userScripts(String? bundle) =>
      UnmodifiableListView([
        if (bundle != null)
          UserScript(
            groupName: 'novelforge-engine',
            source: credentials.scriptSource(bundle),
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: true,
          ),
      ]);

  /// Registers the handler the engine posts to. Every message is validated
  /// before it reaches [onMessage].
  void attach(InAppWebViewController controller) {
    controller.addJavaScriptHandler(
      handlerName: engineHandlerName,
      callback: (JavaScriptHandlerFunctionData data) {
        // The engine runs in the main frame only; iframes never count.
        if (!data.isMainFrame || data.args.isEmpty) return null;
        final message = parseEngineMessage(
          data.args.first,
          expectedNonce: credentials.tabNonce,
        );
        if (message != null) onMessage(message);
        return null;
      },
    );
  }

  Future<void> send(
    InAppWebViewController controller,
    EngineCommand command, [
    Object? argument,
  ]) async {
    try {
      await controller.evaluateJavascript(
        source: credentials.commandSource(command, argument),
      );
    } on Object {
      // The page may be navigating away; the next READY re-syncs state.
    }
  }

  Future<void> setDevOverlay(
    InAppWebViewController controller, {
    required bool enabled,
  }) => send(
    controller,
    enabled ? EngineCommand.devOverlayOn : EngineCommand.devOverlayOff,
  );
}
