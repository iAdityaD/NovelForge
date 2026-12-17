import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/app/router.dart';
import 'package:novelforge/core/navigation/routes.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../helpers.dart';

/// Android accessibility guidelines (UI_UX.md; M6): tap targets of at
/// least 48 dp, a label on everything tappable, and readable text contrast
/// on the main screens.
void main() {
  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    final container = ProviderContainer(overrides: testOverrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    // The app opens on Library; start in Browse.
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> expectGuidelines(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  testWidgets('home page and menu', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    await expectGuidelines(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await expectGuidelines(tester);
    handle.dispose();
  });

  testWidgets('a web page with its header and page menu', (tester) async {
    final handle = tester.ensureSemantics();
    final container = await pumpApp(tester);
    final id = container.read(tabsControllerProvider).activeTabId!;
    container.read(tabsControllerProvider.notifier)
      ..navigate(id, 'https://read.test/hero/chapter-1')
      ..onLoadStopped(id);
    await tester.pumpAndSettle();
    await expectGuidelines(tester);
    await tester.tap(find.byTooltip('Page options'));
    await tester.pumpAndSettle();
    await expectGuidelines(tester);
    handle.dispose();
  });

  for (final route in [
    AppRoutes.history,
    AppRoutes.bookmarks,
    AppRoutes.adBlocker,
    AppRoutes.siteRules,
    AppRoutes.browserSettings,
    AppRoutes.developer,
  ]) {
    testWidgets('screen $route', (tester) async {
      final handle = tester.ensureSemantics();
      final container = await pumpApp(tester);
      unawaited(container.read(appRouterProvider).push(route));
      await tester.pumpAndSettle();
      await expectGuidelines(tester);
      handle.dispose();
    });
  }
}
