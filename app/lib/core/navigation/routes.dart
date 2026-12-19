/// Route paths shared across features. Features navigate by path so they
/// never import each other (ARCHITECTURE.md, module rules).
///
/// Five destinations sit in the app shell's navigation bar: Library,
/// Updates, Browse, History and More (DECISIONS.md D32). Each keeps its own
/// back stack, so the browser and its tabs stay alive while another
/// destination is open. Deeper screens (settings, the reader) open above
/// the shell.
abstract final class AppRoutes {
  // Shell destinations.
  static const library = '/library';
  static const updates = '/updates';
  static const browse = '/browse';
  static const history = '/history';
  static const more = '/more';

  /// A library title's own screen: details, chapters, updates, migrate.
  static String title(int id) => '$library/title/$id';
  static String migrate(int id) => '${title(id)}/migrate';

  // Above the shell.
  static const bookmarks = '/bookmarks';
  static const developer = '/developer';
  static const adBlocker = '/settings/ad-blocker';
  static const redirects = '/settings/redirects';
  static const siteRules = '/settings/site-rules';
  static const browserSettings = '/settings/browser';
  static const appearance = '/settings/appearance';
  static const updateSettings = '/settings/updates';
  static const about = '/settings/about';

  /// Full-screen reader; pass a ReaderRequest as the route's extra.
  static const reader = '/reader';

  /// Reader mode for text chapters; pass a ReaderRequest as the extra.
  static const textReader = '/reader/text';
}
