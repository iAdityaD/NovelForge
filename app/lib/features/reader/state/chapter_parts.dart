import '../../../engine_host/bridge/engine_models.dart';

/// Pages of a chapter split over several page URLs, put together in order
/// as the parts arrive.
class ChapterPartPages {
  ChapterPartPages({
    required this.parts,
    required List<ChapterPage> currentPages,
  }) : _loaded = {parts.current: currentPages};

  final ChapterParts parts;
  final Map<int, List<ChapterPage>> _loaded;
  final Set<int> _failed = {};

  int get partCount => parts.urls.length;

  /// Parts still to load: the ones after the current part first (where the
  /// user is going), then the ones before it.
  List<int> get loadOrder => [
    for (var n = parts.current + 1; n <= partCount; n++) n,
    for (var n = 1; n < parts.current; n++) n,
  ];

  bool get isComplete => _loaded.length + _failed.length >= partCount;
  int get failedCount => _failed.length;

  /// Every loaded page in part order, renumbered from 0.
  List<ChapterPage> get pages {
    final pages = <ChapterPage>[];
    for (var n = 1; n <= partCount; n++) {
      for (final page in _loaded[n] ?? const <ChapterPage>[]) {
        pages.add(page.copyWith(index: pages.length));
      }
    }
    return pages;
  }

  /// Number of pages before part [n] among the loaded ones.
  int offsetOf(int n) {
    var count = 0;
    for (var part = 1; part < n; part++) {
      count += _loaded[part]?.length ?? 0;
    }
    return count;
  }

  /// Adds part [n]'s pages (updating the current part when lazy pages
  /// arrive). Returns how many pages now sit before the current part's
  /// first page that did not before, so the view can stay where it is.
  int add(int n, List<ChapterPage> pages) {
    final before = offsetOf(parts.current);
    if (pages.isEmpty && n != parts.current) {
      _failed.add(n);
    } else {
      _loaded[n] = pages;
      _failed.remove(n);
    }
    return offsetOf(parts.current) - before;
  }

  void fail(int n) => _failed.add(n);
}
