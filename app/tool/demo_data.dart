// Shared demo data and image helpers for the tools in this folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/core/library/library_status.dart';
import 'package:novelforge/data/repositories/ad_block_repository.dart';
import 'package:novelforge/data/repositories/bookmark_repository.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/data/repositories/shortcut_repository.dart';
import 'package:novelforge/data/repositories/site_icon_repository.dart';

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

/// Fake page images by number, for the reader's image fetcher.
Future<List<Uint8List>> fakePages(WidgetTester tester) async {
  final pages = <Uint8List>[];
  await tester.runAsync(() async {
    for (var i = 1; i <= 6; i++) {
      pages.add(await fakePage(i));
    }
  });
  return pages;
}

/// A container with history, bookmarks, shortcuts, a filter list, library
/// titles and site icons, like a phone after a week of use.
Future<ProviderContainer> demoContainer(WidgetTester tester) async {
  final pages = await fakePages(tester);
  final container = ProviderContainer(
    overrides: testOverrides(
      fetcher: (url, {required referer, userAgent}) async {
        final number = int.parse(url.pathSegments.last.replaceAll('.jpg', ''));
        return pages[number % pages.length];
      },
    ),
  );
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
  return container;
}
