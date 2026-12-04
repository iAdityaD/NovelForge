/// Route paths shared across features. Features navigate by path so they
/// never import each other (ARCHITECTURE.md, module rules).
abstract final class AppRoutes {
  static const browse = '/browse';
  static const history = '/history';
  static const more = '/more';
  static const bookmarks = '/more/bookmarks';
  static const developer = '/more/developer';
}
