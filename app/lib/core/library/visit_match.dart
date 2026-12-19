/// Matching a visited page to a comic in the library (D35). Pure functions,
/// so the rules are unit-tested without a database.
library;

/// [url] without its fragment, query order kept, and without a trailing
/// slash on the path, with `www.` dropped from the host. Two addresses
/// that differ only in these are the same page.
String comparableUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty) return url.trim();
  final host = uri.host.toLowerCase();
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  final query = uri.hasQuery ? '?${uri.query}' : '';
  return '${host.startsWith('www.') ? host.substring(4) : host}$path$query';
}

/// Whether [url] is a page under the comic's own address: the title page
/// `site.com/manga/solo-leveling` owns `site.com/manga/solo-leveling/ch-3`
/// but not `site.com/manga/solo-leveling-2` or the title page itself.
/// Title pages at the site root (`site.com/`) own nothing, or every page
/// of the site would count.
bool isUnderTitle(String url, String titleUrl) {
  final page = Uri.tryParse(url.trim());
  final title = Uri.tryParse(titleUrl.trim());
  if (page == null || title == null) return false;
  if (comparableUrl('${page.scheme}://${page.host}') !=
      comparableUrl('${title.scheme}://${title.host}')) {
    return false;
  }
  final titleSegments = title.pathSegments.where((s) => s.isNotEmpty).toList();
  final pageSegments = page.pathSegments.where((s) => s.isNotEmpty).toList();
  if (titleSegments.isEmpty || pageSegments.length <= titleSegments.length) {
    return false;
  }
  for (var i = 0; i < titleSegments.length; i++) {
    if (pageSegments[i] != titleSegments[i]) return false;
  }
  return true;
}

final RegExp _chapterNumber = RegExp(
  r'(?:chapter|chap|ch|episode|ep)[\s._-]*(\d+(?:[._]\d+)?)',
  caseSensitive: false,
);

/// The chapter number in a chapter page's title or address, such as 27 in
/// "Solo Leveling Chapter 27" or `/chapter-27/`, or null.
double? chapterNumberIn(String text) {
  final match = _chapterNumber.firstMatch(text);
  if (match == null) return null;
  return double.tryParse(match.group(1)!.replaceAll('_', '.'));
}

/// A short label for a chapter page the library did not list: "Chapter
/// 27" when a number is found, else the page title, else the last part of
/// the address.
String chapterLabelFor(String url, String pageTitle) {
  final number = chapterNumberIn(pageTitle) ?? chapterNumberIn(url);
  if (number != null) {
    final whole = number == number.roundToDouble();
    return 'Chapter ${whole ? number.toInt() : number}';
  }
  final title = pageTitle.trim();
  if (title.isNotEmpty) return title;
  final segments = Uri.tryParse(url)?.pathSegments.where((s) => s.isNotEmpty);
  return segments == null || segments.isEmpty ? url : segments.last;
}

final RegExp _titleSeparator = RegExp(r'\s+[|–—]\s+|\s+-\s+');
final RegExp _siteWords = RegExp(
  r'\b(read|online|free|manga|manhwa|manhua|webtoon|comics?)\b',
  caseSensitive: false,
);

/// A guess at a comic's name from its page title, for the user to edit:
/// "Solo Leveling - Read Manga Online Free | MangaSite" → "Solo Leveling".
/// The first part that is not made only of words like "read manga online".
String comicNameFromPageTitle(String pageTitle) {
  final parts = pageTitle
      .split(_titleSeparator)
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty);
  for (final part in parts) {
    if (part.replaceAll(_siteWords, '').trim().isNotEmpty) return part;
  }
  return pageTitle.trim();
}
