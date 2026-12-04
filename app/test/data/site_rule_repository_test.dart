import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/repositories/site_rule_repository.dart';

import '../helpers.dart';

void main() {
  test('saves one rule per host, logs corrections and undoes', () async {
    final database = createTestDatabase();
    addTearDown(database.close);
    final rules = SiteRuleRepository(database);

    final first = await rules.save(
      'https://www.read.test/hero/chapter-1',
      (content: '#reader', next: null, prev: null),
      verdict: (kind: 'other', confidence: 0.3, pageCount: 0, next: null),
      rulePageCount: 12,
    );
    expect(first, isNull);
    final saved = await rules.ruleFor('https://read.test/other/chapter-9');
    expect(saved!.host, 'read.test');
    expect(SiteRuleRepository.wireRule(saved), {'content': '#reader'});
    expect(await rules.correctionCount(), 1);

    // A private tab saves without a log entry; the old rule comes back.
    final replaced = await rules.save('https://read.test/x', (
      content: '#reader',
      next: 'a.next',
      prev: null,
    ));
    expect(replaced!.next, isNull);
    expect(await rules.correctionCount(), 1);
    await rules.restore(replaced);
    expect((await rules.ruleFor('https://read.test/x'))!.next, isNull);

    await rules.setStale('https://read.test/x', stale: true);
    expect((await rules.ruleFor('https://read.test/x'))!.stale, isTrue);

    final removed = await rules.delete('read.test');
    expect(await rules.ruleFor('https://read.test/x'), isNull);
    await rules.restore(removed!);
    expect(await rules.watchAll().first, hasLength(1));
    expect(SiteRuleRepository.wireRule(null), isNull);
  });
}
