import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/routes.dart';

/// App screens that can sit on the home page next to sites.
enum HomeTool {
  history(
    'novelforge:history',
    'History',
    Icons.history_rounded,
    AppRoutes.history,
  ),
  bookmarks(
    'novelforge:bookmarks',
    'Bookmarks',
    Icons.bookmark_outline_rounded,
    AppRoutes.bookmarks,
  ),
  developer(
    'novelforge:developer',
    'Developer',
    Icons.code_rounded,
    AppRoutes.developer,
  );

  const HomeTool(this.url, this.label, this.icon, this.route);

  /// Stored as the shortcut's URL.
  final String url;
  final String label;
  final IconData icon;
  final String route;

  static HomeTool? fromUrl(String url) {
    for (final tool in values) {
      if (tool.url == url) return tool;
    }
    return null;
  }
}
