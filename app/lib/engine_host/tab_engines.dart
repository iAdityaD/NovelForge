import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/repositories/browser_settings_repository.dart';
import '../data/repositories/learned_recipe_repository.dart';
import '../data/repositories/recipe_source_repository.dart';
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
    this.recipeFor,
  });

  final void Function(String tabId, EngineMessage message) onMessage;
  final bool Function() devOverlayEnabled;

  /// The site rule for a page (`setRule` argument), or null (v5).
  final Future<Map<String, String>?> Function(String url)? ruleFor;

  /// The learned recipe for a page (`setRecipe` argument), or null (v8).
  final Future<Map<String, String>?> Function(String url)? recipeFor;
  final Map<String, TabEngine> _engines = {};
  final Set<String> _privateTabs = {};

  /// Whether [tabId] is a private tab: nothing is learned there.
  bool isPrivate(String tabId) => _privateTabs.contains(tabId);
  final Map<String, InAppWebViewController> _controllers = {};

  TabEngine engineFor(String tabId) => _engines.putIfAbsent(
    tabId,
    () => TabEngine(onMessage: (message) => _handle(tabId, message)),
  );

  void attach(
    String tabId,
    InAppWebViewController controller, {
    bool isPrivate = false,
  }) {
    _controllers[tabId] = controller;
    if (isPrivate) _privateTabs.add(tabId);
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
    final rules = ruleFor;
    if (rules != null) {
      unawaited(_sendFor(tabId, message.url, rules, EngineCommand.setRule));
    }
    final recipes = recipeFor;
    if (recipes != null) {
      unawaited(_sendFor(tabId, message.url, recipes, EngineCommand.setRecipe));
    }
  }

  Future<void> _sendFor(
    String tabId,
    String url,
    Future<Map<String, String>?> Function(String url) lookup,
    EngineCommand command,
  ) async {
    final argument = await lookup(url);
    if (argument != null) await sendCommand(tabId, command, argument);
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
    _privateTabs.remove(tabId);
    _engines.remove(tabId);
    _controllers.remove(tabId);
  }
}

@Riverpod(keepAlive: true)
TabEngines tabEngines(Ref ref) {
  final rules = ref.read(siteRuleRepositoryProvider);
  final recipes = ref.read(learnedRecipeRepositoryProvider);
  final sources = ref.read(recipeSourceRepositoryProvider);
  // What each page last taught: a page analysed again (more images, a
  // changed kind) must not count as a second page agreeing.
  final taught = <String, String>{};
  late final TabEngines engines;
  engines = TabEngines(
    onMessage: (tabId, message) {
      ref.read(engineResultsProvider.notifier).onMessage(tabId, message);
      // Sure pages teach their host's recipe, in developer mode and never
      // in private tabs (ENGINE.md §7.2).
      final learned = message is PageAnalyzed ? message.analysis.learned : null;
      if (learned != null &&
          !engines.isPrivate(tabId) &&
          (ref.read(learnRecipesProvider).value ?? false)) {
        final url = (message as PageAnalyzed).analysis.url;
        final saved = learned.toSaved();
        if (taught[url] != saved) {
          if (taught.length > 500) taught.clear();
          taught[url] = saved;
          unawaited(recipes.observe(url, saved));
        }
      }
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
    // What this phone learned wins over a shared recipe file (§7.3).
    recipeFor: (url) async =>
        LearnedRecipe.fromSaved(await recipes.activeFor(url))?.toWire() ??
        await sources.recipeFor(url),
  );
  // Keep the setting loaded so the first sure page can read it.
  ref.listen(learnRecipesProvider, (_, _) {});
  ref.listen(
    devOverlayEnabledProvider,
    (_, enabled) => engines.setDevOverlayEverywhere(enabled: enabled),
  );
  return engines;
}
