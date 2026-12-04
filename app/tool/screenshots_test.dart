// Renders the main app screens to PNGs with real fonts, for sharing
// progress without a device. Not part of CI (flutter test only runs test/).
//
//   cd app && SCREENSHOT_DIR=/tmp/shots flutter test tool/screenshots_test.dart
//
// Fonts come from the Flutter SDK cache (FLUTTER_ROOT, or set FONT_DIR).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/app/theme_setting.dart';
import 'package:novelforge/data/repositories/bookmark_repository.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../test/helpers.dart';

final String fontDir =
    Platform.environment['FONT_DIR'] ??
    '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter-sdk'}/bin/cache/artifacts/material_fonts';
final String outDir =
    Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots';

Future<void> loadFonts() async {
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$fontDir/$name').readAsBytes());
  final roboto = FontLoader('Roboto')
    ..addFont(read('Roboto-Regular.ttf'))
    ..addFont(read('Roboto-Medium.ttf'))
    ..addFont(read('Roboto-Bold.ttf'));
  await roboto.load();
  Future<ByteData> asset(String name) async =>
      ByteData.sublistView(await File('assets/fonts/$name').readAsBytes());
  await (FontLoader('Manrope')..addFont(asset('Manrope-Variable.ttf'))).load();
  await (FontLoader('Sora')..addFont(asset('Sora-Variable.ttf'))).load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 400));
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$outDir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('screenshots', (tester) async {
    await tester.runAsync(loadFonts);
    Directory(outDir).createSync(recursive: true);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: testOverrides());
    addTearDown(container.dispose);
    await tester.runAsync(() async {
      final history = container.read(historyRepositoryProvider);
      final rows = [
        (
          'https://www.webtoons.example/solo-leveling/episode-110',
          'Solo Leveling · Episode 110',
        ),
        (
          'https://reader.example.org/manga/one-punch/ch-201',
          'One Punch · Chapter 201',
        ),
        ('https://news.example.com/anime-season', 'Fall anime season guide'),
        (
          'https://www.webtoons.example/solo-leveling/episode-109',
          'Solo Leveling · Episode 109',
        ),
      ];
      for (final (url, title) in rows) {
        await history.recordVisit(url: url, title: title);
      }
      await container
          .read(bookmarkRepositoryProvider)
          .add(
            url: 'https://www.webtoons.example/solo-leveling',
            title: 'Solo Leveling',
          );
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(child: NovelForgeApp()),
      ),
    );
    await tester.pumpAndSettle();

    await shot(tester, '1_start_page');

    await tester.tap(find.text('Search or type a web address').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'solo');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    await shot(tester, '2_address_suggestions');
    Navigator.of(tester.element(find.byType(TextField))).pop();
    await tester.pumpAndSettle();

    final tabs = container.read(tabsControllerProvider.notifier);
    final first = container.read(tabsControllerProvider).activeTabId!;
    tabs.navigate(
      first,
      'https://www.webtoons.example/solo-leveling/episode-110',
    );
    tabs.onTitleChanged(first, 'Solo Leveling · Episode 110');
    tabs.onLoadStopped(first);
    final second = tabs.openTab(
      url: 'https://reader.example.org/manga/one-punch/ch-201',
    );
    tabs.onTitleChanged(second, 'One Punch · Chapter 201');
    tabs.onLoadStopped(second);
    final third = tabs.openTab(url: 'https://news.example.com/anime-season');
    tabs.onTitleChanged(third, 'Fall anime season guide');
    tabs.onLoadStopped(third);
    tabs.openTab();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('4 open tabs'));
    await tester.pumpAndSettle();
    await shot(tester, '3_tab_switcher');
    await tester.tap(find.text('Solo Leveling · Episode 110'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await shot(tester, '4_page_sheet');
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();

    const chapterUrl = 'https://www.webtoons.example/solo-leveling/episode-110';
    container.read(engineResultsProvider.notifier)
      ..onMessage(
        first,
        const EngineReady(engineVersion: '0.1.0', url: chapterUrl),
      )
      ..onMessage(
        first,
        PageAnalyzed(
          PageAnalysis(
            url: chapterUrl,
            seq: 1,
            kind: PageKind.chapterImages,
            confidence: const {PageKind.chapterImages: 0.94},
            signals: const ['pages:42', 'url:chapter', 'nav', 'title:chapter'],
            extraction: ChapterExtraction(
              titleName: 'Solo Leveling',
              chapterLabel: 'Episode 110',
              pages: [
                for (var i = 0; i < 42; i++)
                  ChapterPage(
                    index: i,
                    url: 'https://cdn.webtoons.example/110/$i.jpg',
                    uncertain: i == 41,
                  ),
              ],
              dropped: const [
                DroppedImage(
                  url: 'https://ads.example/a.gif',
                  reason: DropReason.adSize,
                ),
                DroppedImage(
                  url: 'https://ads.example/b.gif',
                  reason: DropReason.adSize,
                ),
                DroppedImage(
                  url: 'https://other.example/promo.jpg',
                  reason: DropReason.externalLink,
                ),
              ],
              prev: const NavLink(
                url: 'https://www.webtoons.example/solo-leveling/episode-109',
                confidence: 0.9,
              ),
              next: const NavLink(
                url: 'https://www.webtoons.example/solo-leveling/episode-111',
                confidence: 0.9,
              ),
            ),
          ),
        ),
      );
    await tester.pumpAndSettle();
    await shot(tester, '4b_reader_chip');
    await tester.tap(find.text('Reader ready'));
    await tester.pumpAndSettle();
    await shot(tester, '4c_chapter_sheet');
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await shot(tester, '5_history');

    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    tabs.openTab(isPrivate: true);
    await tester.pumpAndSettle();
    await shot(tester, '6_private_tab');

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await shot(tester, '7_more');
    await tester.tap(find.text('Developer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await shot(tester, '7b_developer');
    await tester.pageBack();
    await tester.pumpAndSettle();

    container
        .read(appThemeSettingProvider.notifier)
        .select(AppThemeSetting.dark);
    await tester.pumpAndSettle();
    await shot(tester, '8_more_dark');
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('1 open tabs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tabs (4)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New tab').last);
    await tester.pumpAndSettle();
    await shot(tester, '9_start_page_dark');
  });
}
