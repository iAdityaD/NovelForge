import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/app/theme_setting.dart';
import 'package:novelforge/ui/components/brand_mark.dart';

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
  testWidgets('shows the three v1 bottom destinations', (tester) async {
    await pumpApp(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Browse'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('Library'), findsNothing);
  });

  testWidgets('starts on Browse and switches tabs', (tester) async {
    await pumpApp(tester);
    expect(find.byType(Wordmark), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Browsing'), findsOneWidget);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Site rules'), findsOneWidget);
  });

  testWidgets('AMOLED setting uses a pure black surface', (tester) async {
    final container = await pumpApp(tester);
    container
        .read(appThemeSettingProvider.notifier)
        .select(AppThemeSetting.amoled);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(NavigationBar));
    expect(Theme.of(context).colorScheme.surface, Colors.black);
  });
}
