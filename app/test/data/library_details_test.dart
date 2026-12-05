import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/core/library/library_status.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/repositories/library_repository.dart';
import 'package:novelforge/engine_host/bridge/engine_models.dart';
import 'package:novelforge/features/browser/state/series_action.dart';

import '../helpers.dart';

LibraryDraft draftOn(String host, {List<String> tags = const []}) => (
  name: 'Moon River',
  host: host,
  titleUrl: 'https://$host/series/moon-river',
  coverUrl: null,
  coverReferer: null,
  chapters: [
    for (var n = 3; n >= 1; n--)
      (url: 'https://$host/ch-$n', label: 'Chapter $n', number: n.toDouble()),
  ],
  tags: tags,
);

LibraryDetails details({
  LibraryStatus status = LibraryStatus.reading,
  ProgressChoice progress = const ProgressUnchanged(),
  List<String> tags = const [],
}) => (
  status: status,
  language: 'ja',
  score: 7,
  startedOn: DateTime(2026, 12),
  tags: tags,
  progress: progress,
);

void main() {
  late AppDatabase db;
  late LibraryRepository library;
  setUp(() {
    db = createTestDatabase();
    library = LibraryRepository(db);
  });
  tearDown(() => db.close());

  test('saving a draft stores the sheet fields and chapters', () async {
    final id = await library.save(
      draftOn('a.test', tags: ['Action']),
      details(
        status: LibraryStatus.dropped,
        tags: ['Action', 'action', ' Drama '],
        progress: const ProgressReadThrough('https://a.test/ch-2'),
      ),
    );
    final title = (await library.watchById(id).first)!;
    expect(LibraryStatus.fromWire(title.status), LibraryStatus.dropped);
    expect(title.language, 'ja');
    expect(title.score, 7);
    expect(title.startedOn, DateTime(2026, 12));
    expect(decodeTags(title.tags), ['Action', 'Drama']);
    expect(title.readThroughUrl, 'https://a.test/ch-2');
    expect(title.lastChapterLabel, 'Chapter 2');
    expect(await library.watchChapters(id).first, hasLength(3));
    expect(await library.knownTags(), ['Action', 'Drama']);

    await library.setDetails(id, details(progress: const ProgressNone()));
    final cleared = (await library.watchById(id).first)!;
    expect(cleared.readThroughUrl, isNull);
    expect(cleared.lastChapterUrl, isNull);
  });

  test(
    'migrating moves the entry and its progress by chapter number',
    () async {
      final id = await library.save(
        draftOn('old.test'),
        details(progress: const ProgressReadThrough('https://old.test/ch-2')),
      );
      final moved = await library.migrate(id, draftOn('new.test', tags: ['X']));
      expect(moved, id);
      final title = (await library.watchById(id).first)!;
      expect(title.host, 'new.test');
      expect(title.score, 7);
      expect(title.lastChapterUrl, 'https://new.test/ch-2');
      expect(title.readThroughUrl, 'https://new.test/ch-2');
      expect(decodeTags(title.tags), ['X']);
      final chapters = await library.watchChapters(id).first;
      expect(chapters.first.url, 'https://new.test/ch-3');
      expect(await library.watchTitle('old.test', 'Moon River').first, isNull);
    },
  );

  group('series bar action', () {
    final chapters = [
      for (var n = 3; n >= 1; n--)
        TitleChapterLink(
          url: 'https://a.test/ch-$n',
          label: 'Chapter $n',
          number: n.toDouble(),
        ),
    ];
    ReadingProgressEntry saved(int n, int page) => ReadingProgressEntry(
      chapterUrl: 'https://a.test/ch-$n',
      host: 'a.test',
      titleName: 'Moon River',
      chapterLabel: 'Chapter $n',
      pageIndex: page,
      pageCount: 10,
      updatedAt: DateTime(2026),
    );

    test('read first when nothing was read', () {
      final action = seriesAction(
        chapters: chapters,
        entry: null,
        progress: const {},
      );
      expect(action, (
        url: 'https://a.test/ch-1',
        label: 'Read first',
        findFirst: false,
      ));
    });

    test(
      'read first reads the whole list when the page shows its newest part',
      () {
        // Real-site case (MangaFire): the first list page holds 174 to 155.
        final newest = [
          for (var n = 174; n >= 155; n--)
            TitleChapterLink(
              url: 'https://a.test/ch-$n',
              label: 'Chapter $n',
              number: n.toDouble(),
            ),
        ];
        final action = seriesAction(
          chapters: newest,
          entry: null,
          progress: const {},
          listComplete: false,
        );
        expect(action?.label, 'Read first');
        expect(action?.findFirst, isTrue);
        // A list that already reaches chapter 1 is whole, whatever the pager says.
        expect(
          seriesAction(
            chapters: chapters,
            entry: null,
            progress: const {},
            listComplete: false,
          )?.findFirst,
          isFalse,
        );
      },
    );

    test('continues an unfinished chapter, or the one after', () {
      expect(
        seriesAction(
          chapters: chapters,
          entry: null,
          progress: {'https://a.test/ch-2': saved(2, 4)},
        )?.label,
        'Continue Chapter 2',
      );
      expect(
        seriesAction(
          chapters: chapters,
          entry: null,
          progress: {'https://a.test/ch-2': saved(2, 9)},
        )?.url,
        'https://a.test/ch-3',
      );
    });
  });
}
