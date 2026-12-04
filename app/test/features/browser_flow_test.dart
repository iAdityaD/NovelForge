import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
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

    await tester.tap(find.byTooltip('2 open tabs'));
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
    await tester.tap(find.text('History'));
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
  });

  testWidgets('bookmarks screen is reachable from the menu', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('No bookmarks yet'), findsOneWidget);
  });
}
