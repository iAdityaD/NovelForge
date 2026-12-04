/// Double-page spreads: pages 0–1, 2–3, … (the last spread may hold one).
int spreadCount(int pageCount) => (pageCount + 1) ~/ 2;

/// The spread that shows page [page].
int spreadOf(int page) => page ~/ 2;

/// Pages of spread [spread], in reading order.
List<int> pagesOfSpread(int spread, int pageCount) => [
  for (var page = spread * 2; page < spread * 2 + 2 && page < pageCount; page++)
    page,
];
