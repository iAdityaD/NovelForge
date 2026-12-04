import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/core/navigation/open_url_request.dart';
import 'package:novelforge/core/navigation/reader_request.dart';
import 'package:novelforge/data/repositories/reading_progress_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/reader/reader_screen.dart';

import '../../helpers.dart';
import 'reader_logic_test.dart' show chapterAt;

/// A 1×1 PNG.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets('reads a chapter, goes to the next one through the tab and '
      'remembers the page', (tester) async {
    final fetched = <String>[];
    final container = ProviderContainer(
      overrides: testOverrides(
        fetcher: (url, {required referer, userAgent}) async {
          fetched.add('$url <- $referer');
          return tinyPng;
        },
      ),
    );
    addTearDown(container.dispose);
    const ch12 = 'https://read.test/ch-12';
    const ch13 = 'https://read.test/ch-13';
    container.read(engineResultsProvider.notifier)
      ..onMessage('t', const EngineReady(engineVersion: '1', url: ch12))
      ..onMessage('t', PageAnalyzed(chapterAt(ch12, next: ch13)));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ReaderScreen(
            request: ReaderRequest(tabId: 't', isPrivate: false),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(find.byType(RawImage), findsWidgets);
    expect(fetched.first, '$ch12/0.jpg <- $ch12');

    // Center tap shows the controls; the next chapter loads in the tab.
    await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pump();
    expect(container.read(openUrlRequestsProvider)?.url, ch13);
    expect(find.text('Loading chapter…'), findsOneWidget);

    container.read(engineResultsProvider.notifier)
      ..onNavigationStarted('t', ch13)
      ..onMessage('t', const EngineReady(engineVersion: '1', url: ch13))
      ..onMessage('t', PageAnalyzed(chapterAt(ch13, pages: 4)));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Loading chapter…'), findsNothing);
    expect(find.text('1 / 4'), findsOneWidget);

    final saved = await tester.runAsync(
      () => container.read(readingProgressRepositoryProvider).find(ch12),
    );
    expect(saved?.pageCount, 3);
    expect(saved?.titleName, 'Title');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });

  testWidgets('a page without chapter images says so', (tester) async {
    final container = ProviderContainer(overrides: testOverrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ReaderScreen(
            request: ReaderRequest(tabId: 'none', isPrivate: true),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No pages to read here'), findsOneWidget);
  });
}
