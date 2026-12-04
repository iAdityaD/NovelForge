import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../library/library_draft.dart';
import '../library/library_status.dart';

/// Opens [url] in the browser; with [openReader], the reader opens as soon
/// as the engine finds the chapter's pages.
typedef OpenLibraryUrl = void Function(String url, {bool openReader});

/// The library's widgets for other features (the home page shows shelves,
/// the browser opens title sheets) without features importing each other
/// (ARCHITECTURE.md, module rules). The app layer provides them.
class LibraryHooks {
  const LibraryHooks({
    required this.shelf,
    required this.showTitle,
    required this.addTitle,
  });

  /// Cover grid of the titles with a status.
  final Widget Function(LibraryStatus status, OpenLibraryUrl onOpen) shelf;

  /// Title sheet for a library title.
  final Future<void> Function(
    BuildContext context,
    int titleId,
    OpenLibraryUrl onOpen,
  )
  showTitle;

  /// The add-to-library sheet for a series seen on a page. Returns the
  /// saved title's id, or null when the user closed it.
  final Future<int?> Function(BuildContext context, LibraryDraft draft)
  addTitle;
}

/// Set by the app (`app/app.dart`); null where no library is wired, such
/// as isolated widget tests.
final libraryHooksProvider = Provider<LibraryHooks?>(
  (ref) => null,
  dependencies: const [],
);
