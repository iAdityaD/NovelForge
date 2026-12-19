import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/core/library/library_status.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../../helpers.dart';

void main() {
  testWidgets('the header adds a series page by hand, opening a chapter '
      'marks it read, and its sheet moves it between shelves', (tester) async {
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

    Future<void> letDatabaseFinish() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    const url = 'https://read.test/series/moon-river';
    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTabId!;
    tabs
      ..navigate(id, url)
      ..onLoadStopped(id);
    container.read(engineResultsProvider.notifier)
      ..onMessage(id, const EngineReady(engineVersion: '0.1.0', url: url))
      ..onMessage(
        id,
        const PageAnalyzed(
          PageAnalysis(
            url: url,
            seq: 1,
            kind: PageKind.titleDetails,
            confidence: {PageKind.titleDetails: 0.9},
            title: TitleInfo(
              name: 'Moon River',
              chapters: [
                TitleChapterLink(
                  url: 'https://read.test/series/moon-river/chapter-2',
                  label: 'Chapter 2',
                  number: 2,
                ),
                TitleChapterLink(
                  url: 'https://read.test/series/moon-river/chapter-1',
                  label: 'Chapter 1',
                  number: 1,
                ),
              ],
            ),
          ),
        ),
      );
    await letDatabaseFinish();

    // Nothing opens or floats on its own (D35): the header button adds it.
    expect(find.text('Read first'), findsNothing);
    await tester.tap(find.byTooltip('Add to library'));
    await tester.pumpAndSettle();
    expect(find.text('Add this comic to your library'), findsOneWidget);
    // The engine was sure of the name, so it is filled in.
    expect(find.widgetWithText(TextField, 'Moon River'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await letDatabaseFinish();

    // The add sheet: folder, score, a tag, then save.
    expect(find.text('Translated language'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Plan'));
    await tester.pump();
    final sheetList = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first;
    final eight = find.widgetWithText(ChoiceChip, '8');
    await tester.scrollUntilVisible(eight, 120, scrollable: sheetList);
    await tester.pumpAndSettle();
    await tester.tap(eight);
    await tester.pump();
    final addTag = find.text('Add tag');
    await tester.scrollUntilVisible(addTag, 120, scrollable: sheetList);
    await tester.pumpAndSettle();
    await tester.tap(addTag);
    await letDatabaseFinish();
    await tester.enterText(find.byType(TextField), 'Slow burn');
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Plan'));
    await letDatabaseFinish();

    final library = container.read(libraryRepositoryProvider);
    final planned = await tester.runAsync(
      () => library.watchByStatus(LibraryStatus.plan).first,
    );
    expect(planned!.single.name, 'Moon River');
    expect(planned.single.score, 8);
    expect(decodeTags(planned.single.tags), ['Slow burn']);

    // The header button now opens the title sheet with the chapter list.
    await tester.tap(find.byTooltip('In your library'));
    await letDatabaseFinish();
    expect(find.text('2 chapters'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);
    expect(find.textContaining('★ 8/10'), findsOneWidget);

    await tester.tap(find.text(LibraryStatus.plan.label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(LibraryStatus.completed.label).last);
    await letDatabaseFinish();
    final completed = await tester.runAsync(
      () => container
          .read(libraryRepositoryProvider)
          .watchByStatus(LibraryStatus.completed)
          .first,
    );
    expect(completed!.single.name, 'Moon River');

    // Opening a chapter of a library comic marks it read.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    tabs
      ..navigate(id, 'https://read.test/series/moon-river/chapter-1')
      ..onLoadStopped(id);
    await letDatabaseFinish();
    final title = await tester.runAsync(
      () => library.watchById(completed.single.id).first,
    );
    expect(title!.lastChapterLabel, 'Chapter 1');
  });
}
