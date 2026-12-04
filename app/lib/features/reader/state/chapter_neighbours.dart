/// A chapter of the series, from a stored chapter list.
typedef ListedChapter = ({String url, double? number});

/// Next and previous chapters by number from the series' chapter list,
/// for pages whose own links the engine could not find. Chapters without
/// a number are ignored; when several share the nearest number the first
/// listed wins.
({String? next, String? prev}) neighbourChapters(
  List<ListedChapter> chapters, {
  required String currentUrl,
  required double? currentNumber,
}) {
  var number = currentNumber;
  if (number == null) {
    for (final chapter in chapters) {
      if (chapter.url == currentUrl) number = chapter.number;
    }
  }
  if (number == null) return (next: null, prev: null);
  ListedChapter? next;
  ListedChapter? prev;
  for (final chapter in chapters) {
    final value = chapter.number;
    if (value == null || chapter.url == currentUrl) continue;
    if (value > number && (next == null || value < next.number!)) {
      next = chapter;
    }
    if (value < number && (prev == null || value > prev.number!)) {
      prev = chapter;
    }
  }
  return (next: next?.url, prev: prev?.url);
}
