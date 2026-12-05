/// Licensed reading sites offered in the shortcuts editor (D28). Only
/// official publishers' and platforms' own sites; anything else the user
/// adds or imports themselves.
const List<({String url, String name})> officialSites = [
  (url: 'https://www.webtoons.com/', name: 'Webtoon'),
  (url: 'https://mangaplus.shueisha.co.jp/', name: 'Manga Plus'),
  (url: 'https://www.viz.com/', name: 'Viz'),
  (url: 'https://kmanga.kodansha.com/', name: 'K Manga'),
  (url: 'https://tapas.io/', name: 'Tapas'),
  (url: 'https://www.tappytoon.com/', name: 'Tappytoon'),
  (url: 'https://www.lezhinus.com/', name: 'Lezhin'),
  (url: 'https://www.webnovel.com/', name: 'Webnovel'),
  (url: 'https://j-novel.club/', name: 'J-Novel Club'),
];

/// Site home pages from pasted text: any web addresses or bare domains,
/// separated by spaces, commas or new lines, one per host, in order.
List<String> siteRootsFromText(String text) {
  final roots = <String>[];
  final hosts = <String>{};
  for (final raw in text.split(RegExp(r'[\s,;]+'))) {
    var word = raw.trim().replaceAll(RegExp(r'^[<("\x27]+|[>)"\x27.]+$'), '');
    if (word.isEmpty || !word.contains('.')) continue;
    if (!word.contains('://')) word = 'https://$word';
    final uri = Uri.tryParse(word);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) {
      continue;
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty || !host.contains('.') || host.endsWith('.')) continue;
    if (!RegExp(r'^[a-z0-9.-]+$').hasMatch(host)) continue;
    if (!hosts.add(host)) continue;
    roots.add('${uri.scheme}://$host/');
  }
  return roots;
}
