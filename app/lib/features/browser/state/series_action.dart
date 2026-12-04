import '../../../data/db/app_database.dart';
import '../../../engine_host/bridge/engine_models.dart';

/// The main button of the series bar: where it goes and what it says.
typedef SeriesAction = ({String url, String label});

/// "Continue" from what the user read of this series (library entry first,
/// then reading progress saved on this site), else "Read first" (the
/// oldest chapter). Null when the page lists no chapters.
SeriesAction? seriesAction({
  required List<TitleChapterLink> chapters,
  required LibraryTitle? entry,
  required Map<String, ReadingProgressEntry> progress,
}) {
  if (chapters.isEmpty) return null;
  int indexOf(String? url) =>
      url == null ? -1 : chapters.indexWhere((chapter) => chapter.url == url);

  // Chapters are newest first: the one before index i is i - 1.
  SeriesAction? after(int index) => index > 0
      ? (
          url: chapters[index - 1].url,
          label: 'Continue ${chapters[index - 1].label}',
        )
      : null;

  if (entry != null && entry.lastChapterUrl != null) {
    final index = indexOf(entry.lastChapterUrl);
    final finished =
        entry.lastPageCount > 0 &&
        entry.lastPageIndex >= entry.lastPageCount - 1;
    if (!finished) {
      final label = index >= 0 ? chapters[index].label : entry.lastChapterLabel;
      return (url: entry.lastChapterUrl!, label: 'Continue $label'.trim());
    }
    final next = entry.nextChapterUrl;
    if (next != null && indexOf(next) >= 0) {
      return (url: next, label: 'Continue ${chapters[indexOf(next)].label}');
    }
    if (after(index) case final action?) return action;
    if (index == 0) return (url: chapters.first.url, label: 'Read again');
  }

  // Newest chapter with saved progress.
  for (var i = 0; i < chapters.length; i++) {
    final saved = progress[chapters[i].url];
    if (saved == null) continue;
    final finished = saved.pageIndex >= saved.pageCount - 1;
    if (!finished) {
      return (url: chapters[i].url, label: 'Continue ${chapters[i].label}');
    }
    return after(i) ?? (url: chapters[i].url, label: 'Read again');
  }
  return (url: chapters.last.url, label: 'Read first');
}
