import '../../core/navigation/library_hooks.dart';
import 'widgets/library_entry_sheet.dart';
import 'widgets/library_shelf.dart';
import 'widgets/title_sheet.dart';

/// The library's widgets, handed to other features by the app layer.
final LibraryHooks libraryHooks = LibraryHooks(
  shelf: (status, onOpen) => LibraryShelf(status: status, onOpen: onOpen),
  showTitle: showTitleSheet,
  addTitle: (context, draft) async =>
      (await showLibraryEntrySheet(context, draft: draft))?.titleId,
);
