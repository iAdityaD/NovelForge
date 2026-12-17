import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/app/router.dart';
import 'package:novelforge/core/navigation/routes.dart';
import 'package:novelforge/data/repositories/site_rule_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/engine_host/tab_engines.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../../helpers.dart';

/// Records the commands the app sends to the engine.
class RecordingTabEngines extends TabEngines {
  RecordingTabEngines()
    : super(onMessage: (_, _) {}, devOverlayEnabled: () => false);

  final List<(EngineCommand, Object?)> sent = [];

  @override
  Future<bool> sendCommand(
    String tabId,
    EngineCommand command, [
    Object? argument,
  ]) async {
    sent.add((command, argument));
    return true;
  }
}

void main() {
  testWidgets('Fix this page picks pages and next, saves a site rule, and '
      'the rule shows in Site rules', (tester) async {
    final engines = RecordingTabEngines();
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
        tabEnginesProvider.overrideWithValue(engines),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    // The app opens on Library; start in Browse.
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();

    const url = 'https://www.read.test/hero/chapter-12';
    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTabId!;
    tabs
      ..navigate(id, url)
      ..onLoadStopped(id);
    final results = container.read(engineResultsProvider.notifier)
      ..onMessage(id, const EngineReady(engineVersion: '0.1.0', url: url));
    await tester.pumpAndSettle();

    // Nothing found: the reader toggle offers to fix the page.
    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix this page'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing selected yet'), findsOneWidget);
    expect(engines.sent.last, (EngineCommand.pickerStart, 'content'));

    results.onMessage(
      id,
      const PickerResult(
        step: PickerStep.content,
        selector: 'div.reader-area',
        imageCount: 38,
        label: 'div.reader-area',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('38 images selected'), findsOneWidget);
    await tester.tap(find.text('Larger'));
    expect(engines.sent.last.$1, EngineCommand.pickerGrow);

    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
    expect(engines.sent.last, (EngineCommand.pickerStart, 'next'));
    expect(find.text('Skip'), findsOneWidget);
    results.onMessage(
      id,
      const PickerResult(
        step: PickerStep.next,
        selector: 'a.go-next',
        imageCount: 0,
        label: 'Next chapter',
        href: 'https://read.test/hero/chapter-13',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Selected: “Next chapter”'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();

    // Previous is optional: Save works without it.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Rule saved for read.test'), findsOneWidget);
    expect(find.text('Nothing selected yet'), findsNothing);
    expect(engines.sent, contains((EngineCommand.pickerStop, null)));
    expect(engines.sent.last.$1, EngineCommand.setRule);
    expect(engines.sent.last.$2, {
      'content': 'div.reader-area',
      'next': 'a.go-next',
    });
    final repository = container.read(siteRuleRepositoryProvider);
    final (rule, count) = (await tester.runAsync(
      () async =>
          (await repository.ruleFor(url), await repository.correctionCount()),
    ))!;
    expect(rule!.content, 'div.reader-area');
    expect(rule.next, 'a.go-next');
    expect(count, 1);

    // The Site rules screen lists it and deletes with Undo.
    unawaited(container.read(appRouterProvider).push(AppRoutes.siteRules));
    await tester.pumpAndSettle();
    expect(find.text('read.test'), findsOneWidget);
    expect(find.textContaining('Pages · Next'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete rule for read.test'));
    await tester.pumpAndSettle();
    expect(find.text('No site rules yet'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('read.test'), findsOneWidget);
  });

  testWidgets('Cancel stops the picker without saving', (tester) async {
    final engines = RecordingTabEngines();
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(),
        tabEnginesProvider.overrideWithValue(engines),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    // The app opens on Library; start in Browse.
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    const url = 'https://read.test/hero/chapter-12';
    final id = container.read(tabsControllerProvider).activeTabId!;
    container.read(tabsControllerProvider.notifier)
      ..navigate(id, url)
      ..onLoadStopped(id);
    container
        .read(engineResultsProvider.notifier)
        .onMessage(id, const EngineReady(engineVersion: '0.1.0', url: url));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix this page'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing selected yet'), findsNothing);
    expect(engines.sent.last, (EngineCommand.pickerStop, null));
    final rules = await tester.runAsync(
      () => container.read(siteRuleRepositoryProvider).watchAll().first,
    );
    expect(rules, isEmpty);
  });
}
