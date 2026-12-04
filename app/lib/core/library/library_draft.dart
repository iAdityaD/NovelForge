/// A chapter link from a series page, as the library stores it.
typedef LibraryChapterInput = ({String url, String label, double? number});

/// A series as seen on a page, before or while it is added.
typedef LibraryDraft = ({
  String name,
  String host,
  String? titleUrl,
  String? coverUrl,
  String? coverReferer,
  List<LibraryChapterInput> chapters,
  List<String> tags,
});
