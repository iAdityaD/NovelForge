import '../../core/navigation/library_hooks.dart';
import 'widgets/library_shelf.dart';
import 'widgets/title_sheet.dart';

/// The library's widgets, handed to other features by the app layer.
final LibraryHooks libraryHooks = LibraryHooks(
  shelf: (status, onOpen) => LibraryShelf(status: status, onOpen: onOpen),
  showTitle: showTitleSheet,
);
