import '../../../data/db/app_database.dart';

/// How far the user got in a chapter of a library title.
enum ChapterState {
  unread,

  /// Opened in the reader, not finished.
  started,

  /// Read to the last page.
  read,

  /// The chapter to read next.
  next,
}

/// One entry per chapter number. Sites sometimes list two uploads of the
/// same chapter (two scanlation groups); the list shows one row for it,
/// the upload the user opened (the furthest one if both), else the first
/// listed. Chapters without a number are kept as they are.
List<LibraryChapter> oneUploadPerChapter(
  List<LibraryChapter> chapters,
  Map<String, ReadingProgressEntry> progress,
) {
  final chosen = <double, LibraryChapter>{};
  for (final chapter in chapters) {
    final number = chapter.number;
    if (number == null) continue;
    final current = chosen[number];
    if (current == null ||
        _further(progress[chapter.url], progress[current.url])) {
      chosen[number] = chapter;
    }
  }
  return [
    for (final chapter in chapters)
      if (chapter.number == null || identical(chosen[chapter.number], chapter))
        chapter,
  ];
}

bool _further(ReadingProgressEntry? candidate, ReadingProgressEntry? current) {
  if (candidate == null) return false;
  if (current == null) return true;
  if (isFinished(candidate) != isFinished(current)) {
    return isFinished(candidate);
  }
  return candidate.pageIndex > current.pageIndex;
}

/// Whether [entry] reached the last page.
bool isFinished(ReadingProgressEntry entry) =>
    entry.pageIndex >= entry.pageCount - 1;

/// States for [chapters] (newest first, as stored) from the reading
/// progress on the site. "Next" is the oldest unread chapter after the
/// newest chapter the user opened, or the first chapter if none.
///
/// Chapters at or below [readThroughUrl] (marked as read in the
/// add-to-library sheet) count as read unless the reader saved progress
/// for them.
Map<String, ChapterState> chapterStates(
  List<LibraryChapter> chapters,
  Map<String, ReadingProgressEntry> progress, {
  String? readThroughUrl,
}) {
  final states = <String, ChapterState>{};
  var newestOpened = -1;
  var readThrough = chapters.length;
  if (readThroughUrl != null) {
    final index = chapters.indexWhere((c) => c.url == readThroughUrl);
    if (index >= 0) readThrough = index;
  }
  for (var i = 0; i < chapters.length; i++) {
    final entry = progress[chapters[i].url];
    if (entry == null && i >= readThrough) {
      states[chapters[i].url] = ChapterState.read;
      if (newestOpened == -1) newestOpened = i;
      continue;
    }
    if (entry == null) {
      states[chapters[i].url] = ChapterState.unread;
      continue;
    }
    states[chapters[i].url] = isFinished(entry)
        ? ChapterState.read
        : ChapterState.started;
    // Lists are newest first, so the newest opened has the lowest index.
    if (newestOpened == -1) newestOpened = i;
  }
  if (newestOpened == -1) {
    if (chapters.isNotEmpty) states[chapters.last.url] = ChapterState.next;
    return states;
  }
  final opened = chapters[newestOpened];
  if (states[opened.url] == ChapterState.started) return states;
  // The chapter just above the newest finished one, if unread.
  for (var i = newestOpened - 1; i >= 0; i--) {
    if (states[chapters[i].url] == ChapterState.unread) {
      states[chapters[i].url] = ChapterState.next;
      break;
    }
  }
  return states;
}

/// Where "Continue" goes for [title]: the next chapter after a finished
/// one, the unfinished last chapter, or the first chapter / series page
/// for a title not started yet.
({String url, String label})? continueTarget(
  LibraryTitle title,
  List<LibraryChapter> chapters,
  Map<String, ChapterState> states,
) {
  LibraryChapter? withState(ChapterState state) {
    for (final chapter in chapters) {
      if (states[chapter.url] == state) return chapter;
    }
    return null;
  }

  final last = title.lastChapterUrl;
  if (last != null) {
    final finished =
        title.lastPageCount > 0 &&
        title.lastPageIndex >= title.lastPageCount - 1;
    if (!finished) {
      return (
        url: last,
        label: title.lastChapterLabel.isEmpty
            ? 'Resume'
            : 'Resume ${title.lastChapterLabel}',
      );
    }
    final next = withState(ChapterState.next);
    final nextUrl = title.nextChapterUrl ?? next?.url;
    if (nextUrl != null) {
      final label = next != null && next.url == nextUrl ? next.label : '';
      return (
        url: nextUrl,
        label: label.isEmpty ? 'Next chapter' : 'Continue $label',
      );
    }
    return (url: last, label: 'Read again');
  }
  final first = withState(ChapterState.next);
  if (first != null) return (url: first.url, label: 'Start ${first.label}');
  final page = title.titleUrl;
  return page == null ? null : (url: page, label: 'Open series page');
}
