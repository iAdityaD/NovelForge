/// Route paths shared across features. Features navigate by path so they
/// never import each other (ARCHITECTURE.md, module rules).
///
/// The browser is the root. Everything else opens on top of it from the
/// home menu, so the browser and its tabs stay alive underneath
/// (DECISIONS.md D15).
abstract final class AppRoutes {
  static const browse = '/browse';
  static const history = '/history';
  static const bookmarks = '/bookmarks';
  static const developer = '/developer';
  static const adBlocker = '/settings/ad-blocker';
  static const redirects = '/settings/redirects';
  static const siteRules = '/settings/site-rules';
  static const browserSettings = '/settings/browser';

  /// Full-screen reader; pass a ReaderRequest as the route's extra.
  static const reader = '/reader';
}
