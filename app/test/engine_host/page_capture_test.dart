import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/engine_host/dev_tools/page_capture.dart';

void main() {
  test('capture files are named after the site and time', () {
    const capture = PageCapture(
      url: 'https://www.mangafire.to/manga/x',
      html: '',
    );
    expect(
      capture.fileName(DateTime(2026, 12, 5, 11, 3, 9)),
      'mangafire.to-2026-12-05-110309.html',
    );
  });

  test('the header says what the engine decided', () {
    const analysis = PageAnalysis(
      url: 'https://site.test/series/x',
      seq: 1,
      kind: PageKind.titleDetails,
      confidence: {PageKind.titleDetails: 0.666},
      title: TitleInfo(name: 'X', pager: ChapterPager(count: 5, current: 1)),
    );
    final described = describeAnalysis(analysis);
    expect(described['kind'], 'titleDetails');
    expect(described['confidence'], {'titleDetails': 0.67});
    expect(described['title'], {
      'name': 'X',
      'chapters': 0,
      'listPages': 0,
      'pager': {'count': 5, 'current': 1},
    });
  });
}
