import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/core/navigation/reader_request.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/engine_host/tab_engines.dart';
import 'package:novelforge/features/reader/reader_screen.dart';

import '../../helpers.dart';
import '../site_rules/picker_flow_test.dart' show RecordingTabEngines;
import 'reader_logic_test.dart' show chapterAt;

void main() {
  testWidgets('the reader asks the page for pages it has not loaded yet '
      'and stops when none are left (v7)', (tester) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    final engines = RecordingTabEngines();
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(
          fetcher: (url, {required referer, userAgent}) async => png,
        ),
        tabEnginesProvider.overrideWithValue(engines),
      ],
    );
    addTearDown(container.dispose);
    const url = 'https://read.test/ch-12';
    final waiting = chapterAt(url);
    container.read(engineResultsProvider.notifier)
      ..onMessage('t', const EngineReady(engineVersion: '1', url: url))
      ..onMessage(
        't',
        PageAnalyzed(
          waiting.copyWith(
            extraction: waiting.extraction!.copyWith(pendingCount: 38),
          ),
        ),
      );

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
    await tester.pump(const Duration(seconds: 2));
    final asked = engines.sent
        .where((sent) => sent.$1 == EngineCommand.loadPending)
        .length;
    expect(asked, greaterThanOrEqualTo(2));

    // Every page arrived: no more asking.
    container
        .read(engineResultsProvider.notifier)
        .onMessage(
          't',
          PageAnalyzed(chapterAt(url, pages: 6).copyWith(seq: 2)),
        );
    await tester.pump(const Duration(seconds: 1));
    final before = engines.sent.length;
    await tester.pump(const Duration(seconds: 2));
    expect(engines.sent.length, before);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
