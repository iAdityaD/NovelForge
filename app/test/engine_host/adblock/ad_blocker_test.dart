import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/ad_block_repository.dart';
import 'package:novelforge/engine_host/adblock/ad_blocker.dart';
import 'package:novelforge/engine_host/adblock/filter_download.dart';

import '../../helpers.dart';

const _easyList = '''
[Adblock Plus 2.0]
||ads.example^
||cdn.reader.test/ads/
##.ad-box
reader.test##.reader-ad
''';

void main() {
  test('downloads missing lists, compiles them and skips fresh ones', () async {
    final requested = <String>[];
    final container = ProviderContainer(
      overrides: testOverrides(
        filterDownloader: (url, {etag, lastModified}) async {
          requested.add(url.toString());
          if (url.toString().contains('easyprivacy')) {
            throw const FilterDownloadException('Server answered 500');
          }
          return const FilterDownloaded(content: _easyList, etag: 'v1');
        },
      ),
    );
    addTearDown(container.dispose);
    final now = DateTime(2026, 12, 4);
    await container.read(adBlockerProvider.notifier).start(now: now);

    expect(requested, hasLength(2));
    final state = container.read(adBlockerProvider);
    expect(state.loaded, isTrue);
    expect(state.updating, isFalse);
    expect(state.lastError, 'EasyPrivacy: Server answered 500');
    final blocker = container.read(adBlockerProvider.notifier);
    final page = Uri.parse('https://reader.test/ch-1');
    expect(
      blocker.matchRequest(
        url: Uri.parse('https://ads.example/a.js'),
        page: page,
      ),
      isNotNull,
    );
    // Chapter image hosts are never blocked, even when a rule matches.
    expect(
      blocker.matchRequest(
        url: Uri.parse('https://ads.example/1.jpg'),
        page: page,
        chapterImageHosts: {'ads.example'},
      ),
      isNull,
    );
    // The site's own images are never blocked.
    expect(
      blocker.matchRequest(
        url: Uri.parse('https://cdn.reader.test/ads/1.jpg'),
        page: page,
      ),
      isNull,
    );
    expect(
      blocker.matchRequest(
        url: Uri.parse('https://cdn.reader.test/ads/1.js'),
        page: page,
      ),
      isNotNull,
    );
    expect(blocker.cosmeticCss('reader.test'), contains('.reader-ad'));
    expect(blocker.cosmeticCss('other.test'), isNot(contains('.reader-ad')));

    // A day later only the failed list is due.
    requested.clear();
    await blocker.updateLists(now: now.add(const Duration(days: 1)));
    expect(requested, [filterListSources[1].url]);
  });
}
