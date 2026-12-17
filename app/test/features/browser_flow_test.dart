import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/data/repositories/browser_settings_repository.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../helpers.dart';

Future<ProviderContainer> pumpApp(WidgetTester tester) async {
  final container = ProviderContainer(overrides: testOverrides());
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const NovelForgeApp(),
    ),
  );
  await tester.pumpAndSettle();
  // The app opens on Library; these tests start in Browse.
  await tester.tap(find.text('Browse'));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('typing a word in the address screen searches for it', (
    tester,
  ) async {
    final container = await pumpApp(tester);

    await tester.tap(find.text('Search or type a web address').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'solo leveling');
    await tester.pumpAndSettle();
    expect(find.text('Search the web'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    // The page now shows a loading bar that animates until a WebView
    // reports the load finished, so pump a fixed time instead of settling.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    final tab = container.read(tabsControllerProvider).activeTab!;
    expect(tab.url, 'https://duckduckgo.com/?q=solo+leveling');
    expect(find.text('duckduckgo.com'), findsOneWidget);
  });

  testWidgets('tab switcher closes a tab with undo and opens private tabs', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    container
        .read(tabsControllerProvider.notifier)
        .openTab(url: 'https://a.test/');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Open tabs'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Open tabs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open tabs'));
    await tester.pumpAndSettle();
    expect(find.text('Tabs (2)'), findsOneWidget);

    await tester.tap(find.byTooltip('Close tab').first);
    await tester.pumpAndSettle();
    expect(find.text('Tabs (1)'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Tabs (2)'), findsOneWidget);

    await tester.tap(find.text('Private (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No private tabs'), findsOneWidget);
    await tester.tap(find.text('New private tab'));
    await tester.pumpAndSettle();

    final active = container.read(tabsControllerProvider).activeTab!;
    expect(active.isPrivate, isTrue);
    expect(find.text('Private tab'), findsOneWidget);
  });

  testWidgets('tapping a history entry opens it in the browser', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    await container
        .read(historyRepositoryProvider)
        .recordVisit(url: 'https://read.test/ch-7', title: 'Chapter 7');

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    await tester.tap(find.text('Chapter 7'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      container.read(tabsControllerProvider).activeTab?.url,
      'https://read.test/ch-7',
    );
    expect(find.text('read.test'), findsOneWidget);
    // Forward shows up only when there is a page to go forward to.
    expect(find.byTooltip('Forward'), findsNothing);
  });

  testWidgets('bookmarks screen is reachable from the menu', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('No bookmarks yet'), findsOneWidget);
  });

  testWidgets('the header goes home and the menu sets auto reader per site', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTab!.id;
    tabs
      ..navigate(id, 'https://read.test/ch-1')
      ..onLoadStopped(id);
    await tester.pumpAndSettle();

    for (final tooltip in ['Back', 'Reload', 'Page options', 'Home']) {
      expect(find.byTooltip(tooltip), findsOneWidget);
    }
    expect(find.text('read.test'), findsOneWidget);
    // Forward shows up only when there is a page to go forward to.
    expect(find.byTooltip('Forward'), findsNothing);

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Follows the browser setting'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('On read.test'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Auto reader mode').first);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    final repository = container.read(browserSettingsRepositoryProvider);
    final override = await tester.runAsync(
      () => repository.watchSiteAutoReader('read.test').first,
    );
    expect(override, isFalse);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    expect(
      container.read(tabsControllerProvider).activeTab!.isStartPage,
      isTrue,
    );
    expect(find.byTooltip('Page options'), findsNothing);
  });
}
