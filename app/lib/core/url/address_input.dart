/// Turning what the user typed into a URL, and URLs into short labels.
library;

/// Search engine used for queries typed in the address bar.
const String defaultSearchUrl = 'https://duckduckgo.com/?q=';

final RegExp _schemePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');
final RegExp _hostPattern = RegExp(
  r'^(localhost|(\d{1,3}\.){3}\d{1,3}|([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,})(:\d+)?([/?#].*)?$',
);

/// Schemes the address bar opens directly. Anything else is searched for,
/// so typing `javascript:` or `file:` never runs or opens anything.
const Set<String> _openableSchemes = {'http', 'https', 'about'};

/// Resolves address-bar input to the URL to load.
///
/// - `https://a.test/x` stays as is.
/// - `a.test/x` or `localhost:8080` gets `https://` (`http://` for
///   localhost and IP addresses).
/// - Anything else, including text with spaces, becomes a search.
String resolveAddressInput(
  String input, {
  String searchUrl = defaultSearchUrl,
}) {
  final text = input.trim();
  if (text.isEmpty) return '';

  if (_schemePattern.hasMatch(text) && !text.contains(' ')) {
    final uri = Uri.tryParse(text);
    if (uri != null && _openableSchemes.contains(uri.scheme.toLowerCase())) {
      if (uri.scheme.startsWith('http') && uri.host.isEmpty) {
        return _search(text, searchUrl);
      }
      return text;
    }
    // `example.com:8080` parses with scheme "example.com"; treat as a host.
    if (!_hostPattern.hasMatch(text)) return _search(text, searchUrl);
  }

  if (!text.contains(' ') && _hostPattern.hasMatch(text)) {
    final isLocal =
        text.startsWith('localhost') ||
        RegExp(r'^(\d{1,3}\.){3}\d{1,3}').hasMatch(text);
    return '${isLocal ? 'http' : 'https'}://$text';
  }

  return _search(text, searchUrl);
}

String _search(String query, String searchUrl) =>
    '$searchUrl${Uri.encodeQueryComponent(query)}';

/// Short label for the address bar: the host without `www.`, or the raw
/// text when the URL has no host.
String displayHost(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  final host = uri.host;
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// Whether [url] is a normal web page that belongs in history.
bool isRecordableUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// A readable site name from its host: `mangasite.com` → "Mangasite",
/// `my-comics.net` → "My Comics".
String siteNameFromHost(String host) {
  final parts = host
      .toLowerCase()
      .split('.')
      .where((part) => part.isNotEmpty && part != 'www' && part != 'm')
      .toList();
  if (parts.isEmpty) return host;
  final name = parts.length >= 2 ? parts[parts.length - 2] : parts.first;
  return name
      .split(RegExp('[-_]+'))
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(' ');
}
