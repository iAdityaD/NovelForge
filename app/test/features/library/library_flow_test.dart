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
  testWidgets('a series page adds the title to Reading, and its sheet moves '
      'it between shelves', (tester) async {
    final container = ProviderContainer(overrides: testOverrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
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

    await tester.tap(find.text('Add to library · 2 chapters'));
    await letDatabaseFinish();
    expect(find.text('In library · 2 chapters'), findsOneWidget);
    final reading = await tester.runAsync(
      () => container
          .read(libraryRepositoryProvider)
          .watchByStatus(LibraryStatus.reading)
          .first,
    );
    expect(reading!.single.name, 'Moon River');

    // The chip now opens the title sheet with the chapter list.
    ScaffoldMessenger.of(tester.element(find.text('In library · 2 chapters')))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('In library · 2 chapters'));
    await letDatabaseFinish();
    expect(find.text('2 chapters'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);

    await tester.tap(find.text(LibraryStatus.reading.label));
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
  });
}
