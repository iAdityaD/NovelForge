/// Search engines for text typed in the address bar. DuckDuckGo is the
/// default: it needs no account and keeps no search history.
enum SearchEngine {
  duckDuckGo('duckduckgo', 'DuckDuckGo', 'https://duckduckgo.com/?q='),
  google('google', 'Google', 'https://www.google.com/search?q='),
  bing('bing', 'Bing', 'https://www.bing.com/search?q='),
  brave('brave', 'Brave Search', 'https://search.brave.com/search?q=');

  const SearchEngine(this.wireName, this.label, this.searchUrl);

  /// Stored in settings.
  final String wireName;
  final String label;

  /// Query URL; the encoded search text goes at the end.
  final String searchUrl;

  static SearchEngine fromWire(String? value) {
    for (final engine in values) {
      if (engine.wireName == value) return engine;
    }
    return duckDuckGo;
  }
}
