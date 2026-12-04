import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/adblock/filter_set.dart';
import 'package:novelforge/engine_host/adblock/resource_type.dart';
import 'package:novelforge/engine_host/adblock/site_domain.dart';

const _list = r'''
[Adblock Plus 2.0]
! Title: test list
||ads.example^
||tracker.example^$third-party
||cdn.mixed.example/ads/
||scripts.example^$script
||pics.example^$~image
-ad-banner.
/sponsor/*.gif|
@@||ads.example/allowed.js
||popups.example^$popup
@@||friendly.example^$document
@@||nohide.example^$generichide
##.ad-box
##div[id^="ad-"]
###sponsored
nohide.example##.site-ad
news.example##.news-ad
news.example#@#.ad-box
~quiet.example##.loud-ad
#@##sponsored
example.org#?#div:has-text(Ad)
example.org##+js(nowebrtc)
||weird.example^$redirect=noopjs
||bad.example^$csp=script-src 'none'
''';

BlockMatch? block(
  FilterSet set,
  String url, {
  String page = 'reader.test',
  String? accept,
  bool hostRulesOnly = false,
}) {
  final uri = Uri.parse(url);
  return set.matchRequest(
    url: uri,
    types: requestTypes(url: uri, accept: accept),
    pageHost: page,
    hostRulesOnly: hostRulesOnly,
  );
}

void main() {
  final set = FilterSet.parse([_list]);

  test('host rules block the host and its subdomains', () {
    expect(block(set, 'https://ads.example/x.js')?.rule, '||ads.example^');
    expect(block(set, 'https://a.b.ads.example/x.js'), isNotNull);
    expect(block(set, 'https://notads.example/x.js'), isNull);
  });

  test('exceptions win over blocks', () {
    expect(block(set, 'https://ads.example/allowed.js'), isNull);
  });

  test('third-party and type options', () {
    expect(block(set, 'https://tracker.example/t.js'), isNotNull);
    expect(
      block(set, 'https://tracker.example/t.js', page: 'tracker.example'),
      isNull,
    );
    expect(block(set, 'https://scripts.example/a.js'), isNotNull);
    expect(
      block(set, 'https://scripts.example/a.css', accept: 'text/css'),
      isNull,
    );
    // ~image: everything but images.
    expect(block(set, 'https://pics.example/a.js'), isNotNull);
    expect(block(set, 'https://pics.example/a.jpg'), isNull);
  });

  test('path and pattern rules', () {
    expect(block(set, 'https://cdn.mixed.example/ads/1.js'), isNotNull);
    expect(block(set, 'https://cdn.mixed.example/pages/1.js'), isNull);
    expect(block(set, 'https://x.test/img/top-ad-banner.js'), isNotNull);
    expect(block(set, 'https://x.test/sponsor/a/b.gif'), isNotNull);
    expect(block(set, 'https://x.test/sponsor/a/b.gif?x=1'), isNull);
  });

  test('images are only blocked by host rules when asked', () {
    expect(block(set, 'https://x.test/img/top-ad-banner.png'), isNotNull);
    expect(
      block(set, 'https://x.test/img/top-ad-banner.png', hostRulesOnly: true),
      isNull,
    );
    expect(
      block(set, 'https://ads.example/1.png', hostRulesOnly: true),
      isNotNull,
    );
  });

  test('unsupported options leave the rule out', () {
    expect(block(set, 'https://weird.example/a.js'), isNull);
    expect(block(set, 'https://bad.example/a.js'), isNull);
  });

  test('popup rules only match new windows and redirects', () {
    expect(block(set, 'https://popups.example/a.js'), isNull);
    expect(
      set.matchNavigation(
        url: Uri.parse('https://popups.example/land'),
        pageHost: 'reader.test',
      ),
      isNotNull,
    );
    expect(
      set.matchNavigation(
        url: Uri.parse('https://ads.example/land'),
        pageHost: 'reader.test',
      ),
      isNotNull,
    );
    expect(
      set.matchNavigation(
        url: Uri.parse('https://fine.example/'),
        pageHost: 'reader.test',
      ),
      isNull,
    );
  });

  test('whole-site exceptions', () {
    expect(set.allowsPage('www.friendly.example'), isTrue);
    expect(set.allowsPage('reader.test'), isFalse);
  });

  test('cosmetic rules per site', () {
    expect(
      set.genericSelectors,
      containsAll(['.ad-box', 'div[id^="ad-"]', '.loud-ad']),
    );
    // Generic exception `#@##sponsored` removes it everywhere.
    expect(set.genericSelectors, isNot(contains('#sponsored')));
    // Procedural and scriptlet rules are left out.
    expect(set.cosmeticFor('example.org').siteSelectors, isEmpty);

    final news = set.cosmeticFor('m.news.example');
    expect(news.useGeneric, isTrue);
    expect(news.siteSelectors, ['.news-ad']);
    expect(news.genericExceptions, {'.ad-box'});

    expect(set.cosmeticFor('quiet.example').genericExceptions, {'.loud-ad'});
    final nohide = set.cosmeticFor('nohide.example');
    expect(nohide.useGeneric, isFalse);
    expect(nohide.siteSelectors, ['.site-ad']);
  });

  test('hiding CSS groups selectors', () {
    final css = hidingCss(['.a', '.b', '.c'], groupSize: 2);
    expect(css, '.a,.b{display:none!important}\n.c{display:none!important}\n');
  });

  test('request types come from Accept and the extension', () {
    Set<ResourceType> types(String url, [String? accept]) =>
        requestTypes(url: Uri.parse(url), accept: accept);
    expect(types('https://x.test/a', 'image/avif,image/webp,*/*'), {
      ResourceType.image,
    });
    expect(types('https://x.test/a.js'), {ResourceType.script});
    expect(types('https://x.test/a.woff2'), {ResourceType.font});
    expect(types('https://x.test/frame', 'text/html,*/*'), {
      ResourceType.subdocument,
    });
    expect(types('https://x.test/api'), contains(ResourceType.script));
    expect(types('https://x.test/api'), contains(ResourceType.xmlhttprequest));
  });

  test('sites of hosts', () {
    expect(siteOf('cdn.images.example.co.uk'), 'example.co.uk');
    expect(siteOf('www.reader.test'), 'reader.test');
    expect(isThirdParty('cdn.reader.test', 'reader.test'), isFalse);
    expect(isThirdParty('reader-cdn.test', 'reader.test'), isTrue);
  });
}
