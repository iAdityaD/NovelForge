import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/core/settings/theme_setting.dart';

import 'helpers.dart';

Future<ProviderContainer> pumpApp(WidgetTester tester) async {
  // A phone, so the shell shows its bottom navigation bar.
  tester.view
    ..physicalSize = const Size(412, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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

/// Opens the Browse destination from the navigation bar.
Future<void> openBrowse(WidgetTester tester) async {
  await tester.tap(find.text('Browse'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens on Library with the five destinations', (tester) async {
    await pumpApp(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    for (final label in ['Library', 'Updates', 'Browse', 'History', 'More']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Your library is empty'), findsOneWidget);
  });

  testWidgets('Browse shows the home page with search, tabs and menu', (
    tester,
  ) async {
    await pumpApp(tester);
    await openBrowse(tester);

    expect(find.text('Search or type a web address'), findsOneWidget);
    expect(find.text('Shortcuts'), findsOneWidget);
    expect(find.text('Add site'), findsOneWidget);
    expect(find.byTooltip('1 open tabs'), findsOneWidget);
    expect(find.byTooltip('Menu'), findsOneWidget);
  });

  testWidgets('the browser menu switches to History', (tester) async {
    await pumpApp(tester);
    await openBrowse(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Site rules'), findsOneWidget);

    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(find.text('Browsing'), findsOneWidget);

    await openBrowse(tester);
    expect(find.text('Shortcuts'), findsOneWidget);
  });

  testWidgets('More opens each settings screen above the shell', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('AMOLED black'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Ad-blocker and redirects'), findsOneWidget);
  });

  testWidgets('AMOLED setting uses a pure black surface', (tester) async {
    final container = await pumpApp(tester);
    container
        .read(appThemeSettingProvider.notifier)
        .select(AppThemeSetting.amoled);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Your library is empty'));
    expect(Theme.of(context).colorScheme.surface, Colors.black);
  });
}
