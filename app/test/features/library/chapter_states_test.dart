import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/features/library/state/chapter_states.dart';

LibraryChapter chapter(int number) => LibraryChapter(
  titleId: 1,
  url: 'https://site.test/ch-$number',
  label: 'Chapter $number',
  number: number.toDouble(),
  position: 10 - number,
);

ReadingProgressEntry progress(int number, int page, {int count = 20}) =>
    ReadingProgressEntry(
      chapterUrl: 'https://site.test/ch-$number',
      host: 'site.test',
      titleName: 'T',
      chapterLabel: 'Chapter $number',
      pageIndex: page,
      pageCount: count,
      updatedAt: DateTime(2026),
    );

LibraryTitle title({
  String? lastUrl,
  int page = 0,
  int count = 0,
  String? next,
  String? titleUrl,
}) => LibraryTitle(
  id: 1,
  titleKey: 'site.test|t',
  name: 'T',
  host: 'site.test',
  titleUrl: titleUrl,
  status: 'reading',
  trackUpdates: true,
  addedAt: DateTime(2026),
  updatedAt: DateTime(2026),
  lastChapterUrl: lastUrl,
  lastChapterLabel: lastUrl == null ? '' : 'Chapter ${lastUrl.split('-').last}',
  lastPageIndex: page,
  lastPageCount: count,
  nextChapterUrl: next,
  tags: '',
);

void main() {
  // Newest first, as series pages list them.
  final chapters = [for (var n = 5; n >= 1; n--) chapter(n)];

  Map<String, ReadingProgressEntry> byUrl(List<ReadingProgressEntry> list) => {
    for (final entry in list) entry.chapterUrl: entry,
  };

  test('nothing read: the first chapter is next', () {
    final states = chapterStates(chapters, const {});
    expect(states['https://site.test/ch-1'], ChapterState.next);
    expect(
      states.values.where((state) => state == ChapterState.next),
      hasLength(1),
    );
    expect(continueTarget(title(), chapters, states)?.label, 'Start Chapter 1');
  });

  test('after finishing chapter 2, chapter 3 is next', () {
    final states = chapterStates(
      chapters,
      byUrl([progress(1, 19), progress(2, 19)]),
    );
    expect(states['https://site.test/ch-1'], ChapterState.read);
    expect(states['https://site.test/ch-2'], ChapterState.read);
    expect(states['https://site.test/ch-3'], ChapterState.next);
    expect(states['https://site.test/ch-4'], ChapterState.unread);
    final target = continueTarget(
      title(lastUrl: 'https://site.test/ch-2', page: 19, count: 20),
      chapters,
      states,
    );
    expect(target?.url, 'https://site.test/ch-3');
    expect(target?.label, 'Continue Chapter 3');
  });

  test('a chapter left halfway is resumed', () {
    final states = chapterStates(chapters, byUrl([progress(3, 5)]));
    expect(states['https://site.test/ch-3'], ChapterState.started);
    expect(states.values.where((state) => state == ChapterState.next), isEmpty);
    final target = continueTarget(
      title(lastUrl: 'https://site.test/ch-3', page: 5, count: 20),
      chapters,
      states,
    );
    expect(target?.url, 'https://site.test/ch-3');
    expect(target?.label, 'Resume Chapter 3');
  });

  test(
    'without a chapter list, the reader next link or series page is used',
    () {
      expect(
        continueTarget(
          title(
            lastUrl: 'https://site.test/ch-9',
            page: 19,
            count: 20,
            next: 'https://site.test/ch-10',
          ),
          const [],
          const {},
        )?.url,
        'https://site.test/ch-10',
      );
      expect(
        continueTarget(
          title(titleUrl: 'https://site.test/t/'),
          const [],
          const {},
        )?.label,
        'Open series page',
      );
      expect(continueTarget(title(), const [], const {}), isNull);
    },
  );

  test('chapters marked as read in the sheet count as read', () {
    final states = chapterStates(
      chapters,
      const {},
      readThroughUrl: 'https://site.test/ch-3',
    );
    expect(states['https://site.test/ch-3'], ChapterState.read);
    expect(states['https://site.test/ch-1'], ChapterState.read);
    expect(states['https://site.test/ch-4'], ChapterState.next);
    expect(states['https://site.test/ch-5'], ChapterState.unread);
  });

  group('oneUploadPerChapter', () {
    LibraryChapter upload(int number, String suffix) => LibraryChapter(
      titleId: 1,
      url: 'https://site.test/ch-$number$suffix',
      label: 'Chapter $number',
      number: number.toDouble(),
      position: 0,
    );

    test('keeps the first upload of each chapter number', () {
      final shown = oneUploadPerChapter([
        upload(12, ''),
        upload(11, ''),
        upload(11, '-v2'),
        upload(10, ''),
      ], const {});
      expect(shown.map((c) => c.url), [
        'https://site.test/ch-12',
        'https://site.test/ch-11',
        'https://site.test/ch-10',
      ]);
    });

    test('keeps the upload the user read, and chapters without numbers', () {
      const extra = LibraryChapter(
        titleId: 1,
        url: 'https://site.test/extra',
        label: 'Extra',
        position: 0,
      );
      final read = ReadingProgressEntry(
        chapterUrl: 'https://site.test/ch-11-v2',
        host: 'site.test',
        titleName: 'T',
        chapterLabel: 'Chapter 11',
        pageIndex: 19,
        pageCount: 20,
        updatedAt: DateTime(2026),
      );
      final shown = oneUploadPerChapter(
        [upload(11, ''), upload(11, '-v2'), extra],
        {read.chapterUrl: read},
      );
      expect(shown.map((c) => c.url), [
        'https://site.test/ch-11-v2',
        'https://site.test/extra',
      ]);
    });
  });
}
