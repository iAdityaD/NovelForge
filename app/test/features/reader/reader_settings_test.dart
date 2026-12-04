import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/core/navigation/open_url_request.dart';
import 'package:novelforge/core/navigation/reader_request.dart';
import 'package:novelforge/data/repositories/reader_prefs_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/reader/reader_screen.dart';
import 'package:novelforge/features/reader/state/reader_settings.dart';
import 'package:novelforge/features/reader/state/reading_mode.dart';
import 'package:novelforge/features/reader/state/spreads.dart';
import 'package:novelforge/features/reader/state/tap_zones.dart';
import 'package:novelforge/features/reader/widgets/reader_overlay.dart';

import '../../helpers.dart';
import 'reader_logic_test.dart' show chapterAt;
import 'reader_screen_test.dart' show tinyPng;

void main() {
  group('ReaderSettings', () {
    test('round-trips through JSON', () {
      const settings = ReaderSettings(
        style: PageStyle.double,
        direction: PageDirection.rightToLeft,
        gap: 3,
        progressSize: 6,
        autoNextSeconds: 4,
        hideControls: HideControls.never,
        playSpeed: 1.5,
        zoom: 0.8,
        tapZones: TapZones.kindle,
        pinchToZoom: false,
        orientation: ReaderOrientation.landscape,
        autoPlay: true,
        background: ReaderBackground.white,
      );
      expect(ReaderSettings.fromJson(settings.toJson()), settings);
    });

    test('broken or out-of-range values fall back', () {
      const fallback = ReaderSettings(gap: 2);
      expect(ReaderSettings.fromJson('not json', fallback: fallback), fallback);
      final parsed = ReaderSettings.fromJson(
        '{"gap": 99, "zoom": 9, "style": "scroll", "orientation": null}',
        fallback: fallback,
      );
      expect(parsed.gap, 2);
      expect(parsed.zoom, ReaderSettings.maxZoom);
      expect(parsed.style, PageStyle.longStrip);
      expect(parsed.orientation, isNull);
    });

    test('series settings win; the old site mode adjusts defaults', () {
      const defaults = ReaderSettings();
      expect(
        effectiveSettings(
          defaults: defaults,
          series: null,
          siteMode: ReadingMode.pagedRtl,
        ).isRtl,
        isTrue,
      );
      const series = ReaderSettings(style: PageStyle.double);
      expect(
        effectiveSettings(
          defaults: defaults,
          series: series,
          siteMode: ReadingMode.pagedRtl,
        ),
        series,
      );
    });
  });

  group('tap zones', () {
    const size = Size(300, 600);
    TapAction at(
      double x,
      double y,
      TapZones zones, {
      bool strip = false,
      bool rtl = false,
    }) => tapActionAt(
      Offset(x, y),
      size,
      zones: zones,
      verticalStrip: strip,
      rtl: rtl,
    );

    test('default: thirds, flipped right to left', () {
      expect(at(20, 300, TapZones.standard), TapAction.previous);
      expect(at(280, 300, TapZones.standard), TapAction.next);
      expect(at(150, 300, TapZones.standard), TapAction.menu);
      expect(at(20, 300, TapZones.standard, rtl: true), TapAction.next);
      expect(at(150, 580, TapZones.standard, strip: true), TapAction.next);
    });

    test('none, L shaped, Kindle-ish and edge', () {
      expect(at(20, 300, TapZones.none), TapAction.menu);
      expect(at(250, 50, TapZones.lShaped), TapAction.previous);
      expect(at(20, 550, TapZones.lShaped), TapAction.next);
      expect(at(150, 300, TapZones.lShaped), TapAction.menu);
      expect(at(150, 300, TapZones.kindle), TapAction.next);
      expect(at(40, 300, TapZones.kindle), TapAction.previous);
      expect(at(150, 20, TapZones.kindle), TapAction.menu);
      expect(at(100, 300, TapZones.edge), TapAction.menu);
      expect(at(290, 300, TapZones.edge), TapAction.next);
    });
  });

  test('spreads pair pages', () {
    expect(spreadCount(5), 3);
    expect(spreadOf(3), 1);
    expect(pagesOfSpread(2, 5), [4]);
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    ReaderSettings? defaults,
    String? next,
    int pages = 3,
  }) async {
    final container = ProviderContainer(
      overrides: testOverrides(
        fetcher: (url, {required referer, userAgent}) async => tinyPng,
      ),
    );
    addTearDown(container.dispose);
    if (defaults != null) {
      await tester.runAsync(
        () => container
            .read(readerPrefsRepositoryProvider)
            .setDefaults(defaults.toJson()),
      );
    }
    const url = 'https://read.test/ch-12';
    container.read(engineResultsProvider.notifier)
      ..onMessage('t', const EngineReady(engineVersion: '1', url: url))
      ..onMessage('t', PageAnalyzed(chapterAt(url, pages: pages, next: next)));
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
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
    return container;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }

  bool controlsVisible(WidgetTester tester) =>
      tester.widget<ReaderOverlay>(find.byType(ReaderOverlay)).visible;

  testWidgets('settings sheet switches to double pages and saves defaults', (
    tester,
  ) async {
    final container = await open(tester, pages: 4);
    expect(find.byType(PageView), findsNothing);
    await tester.tap(find.byTooltip('Reader settings'));
    await tester.pumpAndSettle();
    expect(find.text('This series'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SegmentedButton<bool>),
        matching: find.text('Default'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Double page'));
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    final saved = await tester.runAsync(
      () => container.read(readerPrefsRepositoryProvider).watchDefaults().first,
    );
    expect(ReaderSettings.fromJson(saved).style, PageStyle.double);
    Navigator.of(tester.element(find.text('Style'))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    // Two pages side by side.
    expect(
      find.descendant(of: find.byType(Row), matching: find.byType(Expanded)),
      findsAtLeastNWidgets(2),
    );
    await close(tester);
  });

  testWidgets('controls hide on the first scroll, then stay', (tester) async {
    await open(tester, pages: 6);
    expect(controlsVisible(tester), isTrue);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(controlsVisible(tester), isFalse);
    await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(controlsVisible(tester), isTrue);
    await tester.drag(find.byType(ListView), const Offset(0, -100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(controlsVisible(tester), isTrue);
    await close(tester);
  });

  testWidgets('the end of a chapter counts down to the next one', (
    tester,
  ) async {
    const next = 'https://read.test/ch-13';
    final container = await open(
      tester,
      defaults: const ReaderSettings(autoNextSeconds: 2),
      next: next,
      pages: 2,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -20000));
    await tester.pumpAndSettle();
    expect(find.text('Next in 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Next in 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(openUrlRequestsProvider)?.url, next);
    await close(tester);
  });

  testWidgets('auto-scroll moves the strip and stops on a drag', (
    tester,
  ) async {
    await open(tester, pages: 6);
    await tester.tap(find.byTooltip('Auto-scroll'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final list = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(list.position.pixels, greaterThan(50));
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -50));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Auto-scroll'), findsOneWidget);
    await close(tester);
  });
}
