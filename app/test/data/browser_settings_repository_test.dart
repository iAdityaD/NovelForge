import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/browser_settings_repository.dart';

import '../helpers.dart';

void main() {
  test('auto reader is on by default and can be turned off', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = BrowserSettingsRepository(db);

    expect(await repository.watchAutoReader().first, isTrue);
    await repository.setAutoReader(enabled: false);
    expect(await repository.watchAutoReader().first, isFalse);
  });

  test('a site override wins over the global setting until cleared', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = BrowserSettingsRepository(db);
    const host = 'read.test';

    await repository.setSiteAutoReader(host, enabled: false);
    expect(await repository.watchSiteAutoReader(host).first, isFalse);
    // Other sites still follow the browser setting.
    expect(await repository.watchSiteAutoReader('other.test').first, isNull);

    await repository.setSiteAutoReader(host, enabled: null);
    expect(await repository.watchSiteAutoReader(host).first, isNull);
  });

  test('resolveAutoReader prefers the site, then the browser, then on', () {
    expect(resolveAutoReader(site: false, global: true), isFalse);
    expect(resolveAutoReader(site: true, global: false), isTrue);
    expect(resolveAutoReader(site: null, global: false), isFalse);
    expect(resolveAutoReader(site: null, global: null), isTrue);
  });
}
