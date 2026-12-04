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
import 'package:novelforge/core/library/library_status.dart';
import 'package:novelforge/core/settings/theme_setting.dart';
import 'package:novelforge/data/repositories/ad_block_repository.dart';
import 'package:novelforge/data/repositories/bookmark_repository.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/data/repositories/shortcut_repository.dart';
import 'package:novelforge/data/repositories/site_icon_repository.dart';
import 'package:novelforge/engine_host/adblock/blocked_log.dart';
import 'package:novelforge/engine_host/adblock/navigation_guard.dart';
import 'package:novelforge/engine_host/adblock/resource_type.dart';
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

/// A made-up site icon (the real app keeps the icons sites serve).
Future<Uint8List> fakeIcon(Color color, String glyph) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = 64.0;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, size, size),
      const Radius.circular(14),
    ),
    Paint()..color = color,
  );
  final builder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: TextAlign.center,
            fontFamily: 'Sora',
            fontSize: 34,
            fontWeight: FontWeight.w700,
          ),
        )
        ..pushStyle(ui.TextStyle(color: const Color(0xFFFFFFFF)))
        ..addText(glyph);
  final paragraph = builder.build()
    ..layout(const ui.ParagraphConstraints(width: size));
  canvas.drawParagraph(paragraph, Offset(0, (size - paragraph.height) / 2));
  final image = await recorder.endRecording().toImage(64, 64);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// A made-up manga page: a tall panel layout with a big page number.
Future<Uint8List> fakePage(int number) async {
  const width = 720.0;
  const height = 1040.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final hue = (number * 47) % 360;
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, width, height),
    Paint()..color = const Color(0xFFF4F1EC),
  );
  final ink = Paint()
    ..color = const Color(0xFF1C1B1A)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6;
  final panels = [
    const Rect.fromLTWH(28, 28, 664, 380),
    const Rect.fromLTWH(28, 432, 316, 580),
    const Rect.fromLTWH(368, 432, 324, 280),
    const Rect.fromLTWH(368, 736, 324, 276),
  ];
  for (var i = 0; i < panels.length; i++) {
    canvas.drawRect(
      panels[i],
      Paint()
        ..color = HSLColor.fromAHSL(
          1,
          (hue + i * 30) % 360,
          0.35,
          0.78 - i * 0.06,
        ).toColor(),
    );
    canvas.drawRect(panels[i], ink);
  }
  final builder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: TextAlign.center,
            fontFamily: 'Sora',
            fontSize: 160,
            fontWeight: FontWeight.w800,
          ),
        )
        ..pushStyle(ui.TextStyle(color: const Color(0xCC1C1B1A)))
        ..addText('$number');
  final paragraph = builder.build()
    ..layout(const ui.ParagraphConstraints(width: 664));
  canvas.drawParagraph(paragraph, Offset(28, 218 - paragraph.height / 2));
  final image = await recorder.endRecording().toImage(
    width.toInt(),
    height.toInt(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

void main() {
  testWidgets('screenshots', (tester) async {
    await tester.runAsync(loadFonts);
    Directory(outDir).createSync(recursive: true);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final pages = <Uint8List>[];
    await tester.runAsync(() async {
      for (var i = 1; i <= 6; i++) {
        pages.add(await fakePage(i));
      }
    });
    final container = ProviderContainer(
      overrides: testOverrides(
        fetcher: (url, {required referer, userAgent}) async {
          final number = int.parse(
            url.pathSegments.last.replaceAll('.jpg', ''),
          );
          return pages[number % pages.length];
        },
      ),
    );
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
      final shortcuts = container.read(shortcutRepositoryProvider);
      for (final (url, title) in [
        ('https://webtoons.example/', 'Webtoons'),
        ('https://reader.example.org/', 'Example'),
        ('https://inkstone.example/', 'Inkstone'),
        ('https://paneltide.example/', 'Paneltide'),
        ('https://scanlate.example/', 'Scanlate'),
        ('https://news.example.com/', 'Anime News'),
        ('novelforge:bookmarks', 'Bookmarks'),
      ]) {
        await shortcuts.add(url: url, title: title);
      }
      await container
          .read(adBlockRepositoryProvider)
          .saveContent(
            'easylist',
            content: '[Adblock Plus 2.0]\n||ads.example^\n',
          );
      final library = container.read(libraryRepositoryProvider);
      for (final (name, host, status, cover) in [
        ('Ember Court', 'inkstone.example', LibraryStatus.reading, 1),
        ('Paper Lanterns', 'paneltide.example', LibraryStatus.reading, 2),
        ('Tidebound', 'scanlate.example', LibraryStatus.reading, 3),
        ('Night Market', 'inkstone.example', LibraryStatus.paused, 4),
      ]) {
        await library.add(
          name: name,
          host: host,
          status: status,
          titleUrl:
              'https://$host/series/${name.toLowerCase().replaceAll(' ', '-')}',
          coverUrl: 'https://cdn.$host/cover/$cover.jpg',
          coverReferer: 'https://$host/',
        );
        await library.recordReading((
          host: host,
          titleName: name,
          chapterUrl: 'https://$host/read/${cover * 7}',
          chapterLabel: 'Chapter ${cover * 7}',
          chapterNumber: cover * 7.0,
          pageIndex: cover * 3,
          pageCount: 20,
          nextUrl: null,
          titleUrl: null,
        ));
      }
      final icons = container.read(siteIconRepositoryProvider);
      for (final (host, color, glyph) in [
        ('webtoons.example', const Color(0xFF00C46A), 'W'),
        ('inkstone.example', const Color(0xFF3949AB), 'I'),
        ('paneltide.example', const Color(0xFFFF6F00), 'P'),
      ]) {
        await icons.save(host, await fakeIcon(color, glyph));
      }
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(child: NovelForgeApp()),
      ),
    );
    await tester.pumpAndSettle();

    // Let the site icons decode before the first picture.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await shot(tester, '1_home');

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await shot(tester, '1b_shortcuts_editor');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await shot(tester, '1c_menu');
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search or type a web address').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'solo');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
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

    await shot(tester, '4_header');

    await tester.tap(find.text('webtoons.example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    await shot(tester, '2b_search_history');
    Navigator.of(tester.element(find.byType(TextField))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await shot(tester, '4_page_sheet');
    await tester.scrollUntilVisible(
      find.text('Clear cache and site data'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await shot(tester, '4a_page_sheet_settings');
    Navigator.of(tester.element(find.text('Clear browsing history'))).pop();
    await tester.pumpAndSettle();

    final page = Uri.parse(
      'https://www.webtoons.example/solo-leveling/episode-110',
    );
    final log = container.read(blockedLogProvider.notifier)
      ..onPageStarted(first, page.toString());
    for (final (url, type, rule) in [
      (
        'https://securepubads.g.doubleclick.example/tag/js/gpt.js',
        ResourceType.script,
        '||doubleclick.example^',
      ),
      (
        'https://pagead2.adsyndication.example/pagead/js/ads.js',
        ResourceType.script,
        '||adsyndication.example^',
      ),
      (
        'https://www.tagmanager.example/gtag/js?id=G-1',
        ResourceType.script,
        '||tagmanager.example^',
      ),
      (
        'https://cdn.popnetwork.example/banner/300x250.gif',
        ResourceType.image,
        '||popnetwork.example^',
      ),
      (
        'https://stats.tracker.example/collect?v=2',
        ResourceType.xmlhttprequest,
        '||tracker.example^\$third-party',
      ),
    ]) {
      log.addRequest(
        first,
        BlockedRequest(url: Uri.parse(url), type: type, rule: rule),
      );
    }
    log.addNavigation(
      first,
      BlockedNavigation(
        from: page,
        to: Uri.parse('https://win.prizes.example/claim'),
        reason: NavigationBlockReason.noTap,
        isPopup: false,
      ),
    );
    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Blocked on this page'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Blocked on this page'));
    await tester.pumpAndSettle();
    await shot(tester, '12a_page_sheet_ad_blocker');
    await tester.tap(find.text('Blocked on this page'));
    await tester.pumpAndSettle();
    await shot(tester, '12_blocked_on_page');
    Navigator.of(tester.element(find.text('Requests · 5'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ad-blocker and redirects'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Ad-blocker and redirects'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ad-blocker and redirects'));
    await tester.pumpAndSettle();
    await shot(tester, '12b_ad_blocker_settings');
    await tester.pageBack();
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
    // Auto reader mode opens the reader on its own.
    Future<void> settleImages() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await settleImages();
    // Controls show when a chapter opens.
    await shot(tester, '10b_reader_controls');
    await tester.tapAt(const Offset(196, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '10_reader_vertical');
    await tester.tapAt(const Offset(196, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Reader settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '10c_reader_settings');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Single page'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Right to left'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    Navigator.of(tester.element(find.text('Style'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await settleImages();
    await shot(tester, '10d_reader_paged');
    await tester.tap(find.byTooltip('Close reader').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, '4b_reader_chip');

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('What the engine found'));
    await tester.pumpAndSettle();
    await shot(tester, '4c_chapter_sheet');
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();

    const seriesUrl = 'https://www.webtoons.example/solo-leveling';
    tabs
      ..navigate(first, seriesUrl)
      ..onLoadStopped(first);
    container
        .read(engineResultsProvider.notifier)
        .onMessage(
          first,
          PageAnalyzed(
            PageAnalysis(
              url: seriesUrl,
              seq: 2,
              kind: PageKind.titleDetails,
              confidence: const {PageKind.titleDetails: 0.9},
              title: TitleInfo(
                name: 'Solo Leveling',
                coverUrl: 'https://cdn.webtoons.example/cover/5.jpg',
                tags: const ['Action', 'Fantasy', 'Dungeon', 'Webtoon'],
                chapters: [
                  for (var i = 112; i >= 1; i--)
                    TitleChapterLink(
                      url: '$seriesUrl/episode-$i',
                      label: 'Episode $i',
                      number: i.toDouble(),
                    ),
                ],
              ),
            ),
          ),
        );
    Future<void> letDatabaseFinish() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await letDatabaseFinish();
    await shot(tester, '11_series_bar');
    await tester.tap(find.text('Add to library'));
    await letDatabaseFinish();
    await tester.pump(const Duration(milliseconds: 500));
    await settleImages();
    await shot(tester, '11a_add_to_library');
    await tester.tap(find.text('Add to Reading'));
    await letDatabaseFinish();
    await tester.pumpAndSettle();
    await shot(tester, '11d_series_bar_in_library');
    await tester.tap(find.text('Reading'));
    await letDatabaseFinish();
    await tester.pump(const Duration(milliseconds: 500));
    await settleImages();
    await shot(tester, '11b_title_sheet');
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Menu'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await shot(tester, '5_history');
    await tester.pageBack();
    await tester.pumpAndSettle();

    tabs.openTab();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    await settleImages();
    await shot(tester, '11c_home_reading');

    tabs.openTab(isPrivate: true);
    await tester.pumpAndSettle();
    await shot(tester, '6_private_tab');

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Developer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await shot(tester, '7_developer');
    await tester.pageBack();
    await tester.pumpAndSettle();

    container
        .read(appThemeSettingProvider.notifier)
        .select(AppThemeSetting.dark);
    tabs.openTab();
    await tester.pumpAndSettle();
    await shot(tester, '8_home_dark');
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await shot(tester, '9_menu_dark');
  });
}
