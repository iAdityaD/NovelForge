import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'web_view_registry.g.dart';

/// Keeps each tab's native WebView alive while its widget is off screen,
/// and the controller to drive it. Only the active tab's widget is built;
/// the others keep their page state natively.
class WebViewRegistry {
  final Map<String, InAppWebViewKeepAlive> _keepAlives = {};
  final Map<String, InAppWebViewController> _controllers = {};

  InAppWebViewKeepAlive keepAliveFor(String tabId) =>
      _keepAlives.putIfAbsent(tabId, InAppWebViewKeepAlive.new);

  void attach(String tabId, InAppWebViewController controller) =>
      _controllers[tabId] = controller;

  InAppWebViewController? controllerFor(String tabId) => _controllers[tabId];

  /// Destroys the native WebView of a closed tab.
  Future<void> release(String tabId) async {
    _controllers.remove(tabId);
    final keepAlive = _keepAlives.remove(tabId);
    if (keepAlive != null) {
      await InAppWebViewController.disposeKeepAlive(keepAlive);
    }
  }
}

@Riverpod(keepAlive: true)
WebViewRegistry webViewRegistry(Ref ref) => WebViewRegistry();
