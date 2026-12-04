import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/core/settings/theme_setting.dart';

import 'helpers.dart';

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
  return container;
}

void main() {
  testWidgets('opens on the home page with search, tabs and menu', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Search or type a web address'), findsOneWidget);
    expect(find.text('Shortcuts'), findsOneWidget);
    expect(find.text('Add site'), findsOneWidget);
    expect(find.byTooltip('1 open tabs'), findsOneWidget);
    expect(find.byTooltip('Menu'), findsOneWidget);
  });

  testWidgets('the menu opens History and comes back to the browser', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Site rules'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Browsing'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Shortcuts'), findsOneWidget);
  });

  testWidgets('AMOLED setting uses a pure black surface', (tester) async {
    final container = await pumpApp(tester);
    container
        .read(appThemeSettingProvider.notifier)
        .select(AppThemeSetting.amoled);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Shortcuts'));
    expect(Theme.of(context).colorScheme.surface, Colors.black);
  });
}
