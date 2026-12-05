import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/features/browser/state/site_lists.dart';

void main() {
  test('pasted text gives one home page per site', () {
    const text = '''
https://mangafire.to/home
mangahub.io, novelfull.net/genre/x
(https://www.Example.org/path?q=1)  not-a-site  ftp://files.test/
https://mangafire.to/title/y
''';
    expect(siteRootsFromText(text), [
      'https://mangafire.to/',
      'https://mangahub.io/',
      'https://novelfull.net/',
      'https://www.example.org/',
    ]);
  });

  test('official sites are web addresses', () {
    for (final site in officialSites) {
      expect(Uri.parse(site.url).scheme, 'https');
    }
  });
}
