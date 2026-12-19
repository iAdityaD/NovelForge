import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';
import 'package:novelforge/features/reader/text_reader_screen.dart';

import '../../helpers.dart';

void main() {
  testWidgets('a confident novel chapter opens reader mode with its text, '
      'and Next chapter loads the next page', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: testOverrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();

    const url = 'https://read.test/novel/40';
    const next = 'https://read.test/novel/41';
    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTabId!;
    tabs
      ..navigate(id, url)
      ..onLoadStopped(id);
    await tester.pumpAndSettle();

    container.read(engineResultsProvider.notifier)
      ..onMessage(id, const EngineReady(engineVersion: '0.1.0', url: url))
      ..onMessage(
        id,
        const PageAnalyzed(
          PageAnalysis(
            url: url,
            seq: 1,
            kind: PageKind.chapterText,
            confidence: {PageKind.chapterText: 0.95},
            signals: ['text:5'],
            textParagraphs: 3,
            text: TextChapter(
              html:
                  '<h2>The Long Road</h2><p>Lin walked on.</p>'
                  '<p>The <em>wind</em> was cold.</p><p>He kept going.</p>',
              paragraphs: 3,
              titleName: 'Sword Path',
              chapterLabel: 'Chapter 40',
              next: next,
            ),
          ),
        ),
      );
    await tester.pumpAndSettle();

    expect(find.byType(TextReaderScreen), findsOneWidget);
    expect(find.text('The Long Road'), findsOneWidget);
    expect(find.textContaining('Lin walked on.'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Next chapter'), 200);
    await tester.tap(find.text('Next chapter'));
    await tester.pump();
    expect(container.read(tabsControllerProvider).activeTab!.url, next);
  });
}
