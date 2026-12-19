import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/data/repositories/ad_block_repository.dart';
import 'package:novelforge/data/repositories/browser_settings_repository.dart';
import 'package:novelforge/engine_host/adblock/blocked_log.dart';
import 'package:novelforge/engine_host/adblock/navigation_guard.dart';
import 'package:novelforge/engine_host/adblock/resource_type.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../helpers.dart';

void main() {
  testWidgets('the page menu lists what was blocked, allows a redirect and '
      'turns the ad-blocker off for the site', (tester) async {
    final container = ProviderContainer(overrides: testOverrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();

    Future<void> letDatabaseFinish({bool settle = true}) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      if (settle) await tester.pumpAndSettle();
    }

    const url = 'https://reader.test/hero/chapter-12';
    final tabs = container.read(tabsControllerProvider.notifier);
    final id = container.read(tabsControllerProvider).activeTabId!;
    tabs
      ..navigate(id, url)
      ..onLoadStopped(id);
    container.read(blockedLogProvider.notifier)
      ..onPageStarted(id, url)
      ..addRequest(
        id,
        BlockedRequest(
          url: Uri.parse('https://ads.example/tag.js?x=1'),
          type: ResourceType.script,
          rule: '||ads.example^',
        ),
      )
      ..addNavigation(
        id,
        BlockedNavigation(
          from: Uri.parse(url),
          to: Uri.parse('https://landing.example/offer'),
          reason: NavigationBlockReason.noTap,
          isPopup: false,
        ),
      );
    await letDatabaseFinish();

    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    final sheetList = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Blocked on this page'),
      120,
      scrollable: sheetList,
    );
    expect(find.text('1 request · 1 redirect'), findsOneWidget);
    await tester.ensureVisible(find.text('Blocked on this page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blocked on this page'));
    await tester.pumpAndSettle();

    expect(find.text('Blocked on reader.test'), findsOneWidget);
    expect(find.text('ads.example'), findsOneWidget);
    expect(find.text('Script · /tag.js?…'), findsOneWidget);
    expect(find.text('landing.example'), findsOneWidget);
    expect(find.text('Redirect without a tap'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await letDatabaseFinish(settle: false);
    // Allowing continues to where the page wanted to go.
    expect(
      container.read(tabsControllerProvider).activeTab?.url,
      'https://landing.example/offer',
    );
    tabs.onLoadStopped(id);
    await tester.pumpAndSettle();
    final rules = await tester.runAsync(
      () => container.read(adBlockRepositoryProvider).redirectRules(),
    );
    expect(rules!.single.fromHost, 'reader.test');
    expect(rules.single.toHost, 'landing.example');
    expect(rules.single.allow, isTrue);

    // Turn it off on this site (now the one we were allowed to) from the
    // page menu.
    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Blocking ads and trackers here'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Blocking ads and trackers here'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blocking ads and trackers here'));
    await letDatabaseFinish();
    final off = await tester.runAsync(
      () => container
          .read(browserSettingsRepositoryProvider)
          .watchAdBlockOffHosts()
          .first,
    );
    expect(off, {'landing.example'});

    // The settings screen lists the site and turns it back on.
    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ad-blocker and redirects'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Ad-blocker and redirects'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ad-blocker and redirects'));
    await letDatabaseFinish();
    expect(find.text('Block ads and trackers'), findsOneWidget);
    expect(find.text('EasyList · Ads'), findsOneWidget);
    expect(find.text('Not downloaded yet'), findsNWidgets(2));
    await tester.scrollUntilVisible(
      find.text('landing.example'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(
      find.byTooltip('Block ads on landing.example again'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Block ads on landing.example again'));
    await letDatabaseFinish();
    expect(find.text('landing.example'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Allowed and blocked redirects'),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Allowed and blocked redirects'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allowed and blocked redirects'));
    await letDatabaseFinish();
    expect(find.text('landing.example'), findsOneWidget);
    expect(find.text('From reader.test'), findsOneWidget);
  });
}
