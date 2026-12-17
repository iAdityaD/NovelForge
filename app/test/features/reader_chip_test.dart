import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';
import 'package:novelforge/features/reader/reader_screen.dart';

import '../helpers.dart';

void main() {
  testWidgets('a confident chapter opens the reader once, then the chip and '
      'the engine details stay available', (tester) async {
    final container = ProviderContainer(overrides: testOverrides());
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
    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTabId!;
    tabs
      ..navigate(id, url)
      ..onLoadStopped(id);
    await tester.pumpAndSettle();
    expect(find.text('Reader ready'), findsNothing);

    container.read(engineResultsProvider.notifier)
      ..onMessage(id, const EngineReady(engineVersion: '0.1.0', url: url))
      ..onMessage(
        id,
        PageAnalyzed(
          PageAnalysis(
            url: url,
            seq: 1,
            kind: PageKind.chapterImages,
            confidence: const {PageKind.chapterImages: 0.92},
            signals: const ['pages:3', 'nav'],
            extraction: ChapterExtraction(
              titleName: 'Hero Academy',
              chapterLabel: 'Chapter 12',
              pages: [
                for (var i = 0; i < 3; i++)
                  ChapterPage(index: i, url: 'https://cdn.test/$i.jpg'),
              ],
              dropped: const [
                DroppedImage(
                  url: 'https://ads.test/a.gif',
                  reason: DropReason.adSize,
                ),
              ],
              next: const NavLink(
                url: 'https://read.test/hero/chapter-13',
                confidence: 0.9,
              ),
            ),
          ),
        ),
      );
    await tester.pumpAndSettle();

    // Auto reader mode is on by default: the reader opens on its own.
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.byTooltip('Chapters'), findsOneWidget);
    Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
    await tester.pumpAndSettle();

    // Closed for this page: it doesn't reopen, and the chip is there.
    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('Reader ready'), findsOneWidget);
    expect(find.text('3 pages'), findsOneWidget);
    expect(find.text('92%'), findsOneWidget);

    await tester.tap(find.text('Reader ready'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    expect(find.text('3 pages found'), findsOneWidget);
    await tester.tap(find.byTooltip('What the engine found'));
    await tester.pumpAndSettle();
    expect(find.text('Chapter 12'), findsOneWidget);
    expect(find.text('Hero Academy'), findsOneWidget);
    final sheetList = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Standard ad size'),
      200,
      scrollable: sheetList,
    );
    expect(find.text('Standard ad size'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // A new page load clears the offer until the engine reports again.
    container
        .read(engineResultsProvider.notifier)
        .onNavigationStarted(id, 'https://read.test/hero');
    await tester.pumpAndSettle();
    expect(find.text('Reader ready'), findsNothing);
  });
}
