import '../../../data/db/app_database.dart';
import '../../../engine_host/bridge/engine_models.dart';

/// The main button of the series bar: where it goes and what it says.
/// [findFirst] is set when the list on the page is only its newest part,
/// so the first chapter is not on it: the whole list must be read first.
typedef SeriesAction = ({String url, String label, bool findFirst});

/// "Continue" from what the user read of this series (library entry first,
/// then reading progress saved on this site), else "Read first" (the
/// oldest chapter). Null when the page lists no chapters.
SeriesAction? seriesAction({
  required List<TitleChapterLink> chapters,
  required LibraryTitle? entry,
  required Map<String, ReadingProgressEntry> progress,
  bool listComplete = true,
}) {
  if (chapters.isEmpty) return null;
  int indexOf(String? url) =>
      url == null ? -1 : chapters.indexWhere((chapter) => chapter.url == url);

  // Chapters are newest first: the one before index i is i - 1.
  SeriesAction? after(int index) => index > 0
      ? (
          url: chapters[index - 1].url,
          label: 'Continue ${chapters[index - 1].label}',
          findFirst: false,
        )
      : null;

  if (entry != null && entry.lastChapterUrl != null) {
    final index = indexOf(entry.lastChapterUrl);
    final finished =
        entry.lastPageCount > 0 &&
        entry.lastPageIndex >= entry.lastPageCount - 1;
    if (!finished) {
      final label = index >= 0 ? chapters[index].label : entry.lastChapterLabel;
      return (
        url: entry.lastChapterUrl!,
        label: 'Continue $label'.trim(),
        findFirst: false,
      );
    }
    final next = entry.nextChapterUrl;
    if (next != null && indexOf(next) >= 0) {
      return (
        url: next,
        label: 'Continue ${chapters[indexOf(next)].label}',
        findFirst: false,
      );
    }
    if (after(index) case final action?) return action;
    if (index == 0) {
      return (url: chapters.first.url, label: 'Read again', findFirst: false);
    }
  }

  // Newest chapter with saved progress.
  for (var i = 0; i < chapters.length; i++) {
    final saved = progress[chapters[i].url];
    if (saved == null) continue;
    final finished = saved.pageIndex >= saved.pageCount - 1;
    if (!finished) {
      return (
        url: chapters[i].url,
        label: 'Continue ${chapters[i].label}',
        findFirst: false,
      );
    }
    return after(i) ??
        (url: chapters[i].url, label: 'Read again', findFirst: false);
  }
  // The oldest chapter listed is the first only when the list is whole
  // (MangaFire shows chapters 174 to 155 on its first list page).
  final oldest = chapters.last;
  final whole = listComplete || (oldest.number != null && oldest.number! <= 1);
  return (url: oldest.url, label: 'Read first', findFirst: !whole);
}
