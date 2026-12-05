import 'package:material_ui/material_ui.dart';

/// Destructive actions happen right away and offer Undo instead of a
/// confirmation dialog (UI_UX.md, principle 8).
void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
}
