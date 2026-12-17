import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/db/app_database.dart';

/// How Library orders its titles.
enum LibrarySort {
  lastRead('Last read'),
  newChapters('New chapters'),
  name('Name'),
  added('Recently added');

  const LibrarySort(this.label);
  final String label;
}

/// How Library lays out its titles.
enum LibraryLayout {
  comfortable('Covers'),
  compact('Small covers'),
  list('List');

  const LibraryLayout(this.label);
  final String label;
}

/// The sort, layout and filter the user picked in Library's view sheet.
class LibraryView {
  const LibraryView({
    this.sort = LibrarySort.lastRead,
    this.layout = LibraryLayout.comfortable,
    this.onlyWithNewChapters = false,
    this.showSiteNames = true,
  });

  final LibrarySort sort;
  final LibraryLayout layout;
  final bool onlyWithNewChapters;
  final bool showSiteNames;

  LibraryView copyWith({
    LibrarySort? sort,
    LibraryLayout? layout,
    bool? onlyWithNewChapters,
    bool? showSiteNames,
  }) => LibraryView(
    sort: sort ?? this.sort,
    layout: layout ?? this.layout,
    onlyWithNewChapters: onlyWithNewChapters ?? this.onlyWithNewChapters,
    showSiteNames: showSiteNames ?? this.showSiteNames,
  );
}

class LibraryViewNotifier extends Notifier<LibraryView> {
  @override
  LibraryView build() => const LibraryView();

  // A setter would hide the intent at call sites (`notifier.view = ...`).
  // ignore: use_setters_to_change_properties
  void update(LibraryView view) => state = view;
}

final libraryViewProvider = NotifierProvider<LibraryViewNotifier, LibraryView>(
  LibraryViewNotifier.new,
);

/// [titles] filtered by [query] and [view], in the chosen order.
/// [unread] maps a title id to its count of new, unread chapters.
List<LibraryTitle> arrangeTitles(
  List<LibraryTitle> titles, {
  required LibraryView view,
  required Map<int, int> unread,
  String query = '',
}) {
  final needle = query.trim().toLowerCase();
  final list = [
    for (final title in titles)
      if ((needle.isEmpty ||
              title.name.toLowerCase().contains(needle) ||
              title.host.toLowerCase().contains(needle)) &&
          (!view.onlyWithNewChapters || (unread[title.id] ?? 0) > 0))
        title,
  ];
  int byLastRead(LibraryTitle a, LibraryTitle b) {
    final left = a.lastReadAt;
    final right = b.lastReadAt;
    if (left == null && right == null) return b.addedAt.compareTo(a.addedAt);
    if (left == null) return 1;
    if (right == null) return -1;
    return right.compareTo(left);
  }

  list.sort(switch (view.sort) {
    LibrarySort.lastRead => byLastRead,
    LibrarySort.name => (a, b) => a.name.toLowerCase().compareTo(
      b.name.toLowerCase(),
    ),
    LibrarySort.added => (a, b) => b.addedAt.compareTo(a.addedAt),
    LibrarySort.newChapters => (a, b) {
      final byCount = (unread[b.id] ?? 0).compareTo(unread[a.id] ?? 0);
      return byCount != 0 ? byCount : byLastRead(a, b);
    },
  });
  return list;
}
