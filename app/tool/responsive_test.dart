// Responsiveness check: walks every main screen on small and large phones,
// tablets and landscape, with large text and in light, dark and AMOLED,
// and records layout errors (overflows) instead of stopping. Writes a
// report and a screenshot of each screen per run. Not part of CI.
//
//   cd app && RESPONSIVE_DIR=/tmp/responsive flutter test tool/responsive_test.dart
//
// Fonts come from the Flutter SDK cache, as in screenshots_test.dart.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/app/router.dart';
import 'package:novelforge/core/navigation/routes.dart';
import 'package:novelforge/core/settings/theme_setting.dart';
import 'package:novelforge/data/repositories/site_rule_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_message.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';
import 'package:novelforge/engine_host/engine_results.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import 'demo_data.dart';

final String responsiveDir =
    Platform.environment['RESPONSIVE_DIR'] ?? 'build/responsive';

typedef Run = ({
  String device,
  Size size,
  double textScale,
  AppThemeSetting theme,
});

const _phone = Size(412, 915);
const _small = Size(320, 640);
const _landscape = Size(915, 412);
const _tablet = Size(800, 1280);
const _tabletLandscape = Size(1280, 800);

final List<Run> runs = [
  for (final (device, size) in [
    ('small-phone', _small),
    ('phone', _phone),
    ('phone-landscape', _landscape),
    ('tablet', _tablet),
    ('tablet-landscape', _tabletLandscape),
  ])
    for (final scale in [1.0, 1.3, 2.0])
      (
        device: device,
        size: size,
        textScale: scale,
        theme: AppThemeSetting.light,
      ),
  (device: 'phone', size: _phone, textScale: 1.0, theme: AppThemeSetting.dark),
  (
    device: 'phone',
    size: _phone,
    textScale: 1.0,
    theme: AppThemeSetting.amoled,
  ),
  (
    device: 'small-phone',
    size: _small,
    textScale: 2.0,
    theme: AppThemeSetting.dark,
  ),
  (
    device: 'tablet',
    size: _tablet,
    textScale: 1.0,
    theme: AppThemeSetting.amoled,
  ),
];

String runName(Run run) => '${run.device}_x${run.textScale}_${run.theme.name}';

/// Layout problems found, by run, then by screen.
final Map<String, Map<String, List<String>>> report = {};

String describe(FlutterErrorDetails details) {
  final text = details.toString();
  final lines = text.split('\n');
  final first = details.exceptionAsString().split('\n').first;
  final where = lines
      .where(
        (line) => line.contains('package:novelforge/') || line.contains('lib/'),
      )
      .take(2)
      .map((line) => line.trim())
      .join(' | ');
  return where.isEmpty ? first : '$first  [$where]';
}

void main() {
  setUpAll(() => Directory(responsiveDir).createSync(recursive: true));

  tearDownAll(() {
    final buffer = StringBuffer();
    var total = 0;
    for (final MapEntry(key: run, value: screens) in report.entries) {
      for (final MapEntry(key: screen, value: errors) in screens.entries) {
        for (final error in errors.toSet()) {
          buffer.writeln('$run · $screen: $error');
          total++;
        }
      }
    }
    buffer.writeln('$total problems in ${runs.length} runs');
    File('$responsiveDir/report.txt').writeAsStringSync(buffer.toString());
    // ignore: avoid_print
    print(buffer);
  });

  for (final run in runs) {
    testWidgets(runName(run), (tester) async {
      await tester.runAsync(loadFonts);
      tester.view.physicalSize = run.size * 2;
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = run.textScale;
      tester.platformDispatcher.platformBrightnessTestValue =
          run.theme == AppThemeSetting.light
          ? Brightness.light
          : Brightness.dark;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final name = runName(run);
      final dir = Directory('$responsiveDir/$name')
        ..createSync(recursive: true);
      final problems = report.putIfAbsent(name, () => {});
      var screen = 'start';
      final original = FlutterError.onError;
      FlutterError.onError = (details) =>
          problems.putIfAbsent(screen, () => []).add(describe(details));

      Future<void> settle([int frames = 6]) async {
        for (var i = 0; i < frames; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> capture(String screenName) async {
        await settle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${dir.path}/$screenName.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
        });
      }

      /// One screen: runs [open], captures, then [close]. A step that
      /// throws is recorded and the walk goes on.
      Future<void> step(
        String screenName,
        Future<void> Function() open, {
        Future<void> Function()? close,
      }) async {
        screen = screenName;
        try {
          await open();
          await capture(screenName);
        } on Object catch (error) {
          problems
              .putIfAbsent(screenName, () => [])
              .add('step failed: ${error.toString().split('\n').first}');
        }
        try {
          await close?.call();
          await settle(3);
        } on Object catch (error) {
          problems
              .putIfAbsent('$screenName (close)', () => [])
              .add('close failed: ${error.toString().split('\n').first}');
        }
      }

      Future<void> popTop() async {
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        await navigator.maybePop();
        await settle(4);
      }

      Future<void> tapText(String text) async {
        final finder = find.text(text).last;
        await tester.ensureVisible(finder);
        await settle(2);
        await tester.tap(finder);
        await settle();
      }

      Future<void> scrollSheetTo(String text) async {
        await tester.scrollUntilVisible(
          find.text(text),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.text(text).last);
        await settle(2);
      }

      try {
        final container = await demoContainer(tester);
        addTearDown(container.dispose);
        container.read(appThemeSettingProvider.notifier).select(run.theme);
        await tester.runAsync(
          () => container.read(siteRuleRepositoryProvider).save(
            'https://inkstone.example/read/7',
            (content: 'div.reader-area', next: 'a.next', prev: null),
          ),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const RepaintBoundary(child: NovelForgeApp()),
          ),
        );
        await settle(10);
        final router = container.read(appRouterProvider);
        final tabs = container.read(tabsControllerProvider.notifier);
        final first = container.read(tabsControllerProvider).activeTabId!;

        await step('01_home', () async {});
        await step(
          '02_home_reading',
          () => tapText('Reading'),
          close: () => tapText('Home'),
        );
        await step('03_menu', () async {
          await tester.tap(find.byTooltip('Menu'));
          await settle();
        }, close: popTop);
        await step(
          '04_shortcuts_editor',
          () => tapText('Edit'),
          close: () async {
            await tester.tap(find.byTooltip('Close'));
            await settle();
          },
        );
        await step('05_address', () async {
          await tester.tap(find.text('Search or type a web address').last);
          await settle();
          await tester.enterText(find.byType(TextField), 'solo');
          await settle(8);
        }, close: popTop);

        const chapterUrl =
            'https://www.webtoons.example/solo-leveling/episode-110';
        tabs
          ..navigate(first, chapterUrl)
          ..onTitleChanged(first, 'Solo Leveling · Episode 110')
          ..onLoadStopped(first);
        await settle();
        await step('06_header', () async {});
        await step('07_page_sheet', () async {
          await tester.tap(find.byTooltip('Page options'));
          await settle();
        }, close: popTop);
        await step('08_page_sheet_bottom', () async {
          await tester.tap(find.byTooltip('Page options'));
          await settle();
          await scrollSheetTo('Clear cache and site data');
        }, close: popTop);

        // A chapter: auto reader mode opens the reader.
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
                signals: const ['pages:42', 'nav'],
                extraction: ChapterExtraction(
                  titleName: 'Solo Leveling',
                  chapterLabel: 'Episode 110',
                  pages: [
                    for (var i = 0; i < 42; i++)
                      ChapterPage(
                        index: i,
                        url: 'https://cdn.webtoons.example/110/$i.jpg',
                      ),
                  ],
                  dropped: const [
                    DroppedImage(
                      url: 'https://ads.example/a.gif',
                      reason: DropReason.adSize,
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
        await step('09_reader', () => settle(10));
        await step('10_reader_settings', () async {
          await tester.tap(find.byTooltip('Reader settings'));
          await settle(8);
        }, close: popTop);
        await step('11_reader_settings_default', () async {
          await tester.tap(find.byTooltip('Reader settings'));
          await settle(6);
          await tester.tap(
            find
                .descendant(
                  of: find.byType(SegmentedButton<bool>),
                  matching: find.text('Default'),
                )
                .first,
          );
          await settle();
          await scrollSheetTo('Open original page');
        }, close: popTop);
        await step('12_reader_chip', () async {
          await tester.tap(find.byTooltip('Close reader').last);
          await settle(8);
        });
        await step('13_chapter_sheet', () async {
          await tester.tap(find.byTooltip('Page options'));
          await settle();
          await tester.tap(find.byTooltip('What the engine found'));
          await settle();
        }, close: popTop);
        await step(
          '14_fix_this_page',
          () async {
            await tester.tap(find.byTooltip('Page options'));
            await settle();
            await scrollSheetTo('Fix this page');
            await tapText('Fix this page');
            container
                .read(engineResultsProvider.notifier)
                .onMessage(
                  first,
                  const PickerResult(
                    step: PickerStep.content,
                    selector: 'div.reader-area',
                    imageCount: 38,
                    label: 'div.reader-area',
                  ),
                );
            await settle();
          },
          close: () async {
            await tester.tap(find.byTooltip('Cancel'));
            await settle();
          },
        );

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
                    name: 'Solo Leveling: The Shadow Monarch Returns',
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
        await step('15_series_bar', () => settle(8));
        await step(
          '16_add_to_library',
          () => tapText('Add to library'),
          close: () async {
            await tapText('Add to Reading');
            await settle(6);
          },
        );
        await step('17_title_sheet', () => tapText('Reading'), close: popTop);
        await step('18_tab_switcher', () async {
          tabs.openTab(url: 'https://news.example.com/anime');
          await settle();
          await tester.tap(find.byTooltip('Page options'));
          await settle();
          await scrollSheetTo('Open tabs');
          await tapText('Open tabs');
        }, close: popTop);

        for (final (screenName, route) in [
          ('19_history', AppRoutes.history),
          ('20_bookmarks', AppRoutes.bookmarks),
          ('21_developer', AppRoutes.developer),
          ('22_ad_blocker', AppRoutes.adBlocker),
          ('23_redirects', AppRoutes.redirects),
          ('24_site_rules', AppRoutes.siteRules),
          ('25_browser_settings', AppRoutes.browserSettings),
        ]) {
          await step(
            screenName,
            () async {
              unawaited(router.push(route));
              await settle(8);
            },
            close: () async {
              router.pop();
              await settle();
            },
          );
        }
        await step('26_private_home', () async {
          tabs.openTab(isPrivate: true);
          await settle(8);
        });
      } finally {
        FlutterError.onError = original;
      }
    });
  }
}
