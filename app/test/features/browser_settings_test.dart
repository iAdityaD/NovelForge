import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/app/app.dart';
import 'package:novelforge/core/url/search_engine.dart';
import 'package:novelforge/data/repositories/browser_settings_repository.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../helpers.dart';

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

void main() {
  testWidgets('Menu → Browser sets the search engine and auto reader mode', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browser'));
    await tester.pumpAndSettle();
    expect(find.text('DuckDuckGo'), findsOneWidget);

    await tester.tap(find.text('Search engine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google'));
    await tester.pumpAndSettle();
    expect(find.text('Google'), findsOneWidget);
    expect(container.read(searchEngineProvider).value, SearchEngine.google);

    await tester.tap(find.text('Auto reader mode'));
    await tester.pumpAndSettle();
    expect(container.read(autoReaderProvider).value, isFalse);

    // Typing words in the address screen now searches with Google.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search or type a web address').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'moon river');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      container.read(tabsControllerProvider).activeTab!.url,
      'https://www.google.com/search?q=moon+river',
    );
  });
}
