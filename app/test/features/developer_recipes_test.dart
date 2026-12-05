import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/data/repositories/browser_settings_repository.dart';
import 'package:novelforge/data/repositories/learned_recipe_repository.dart';
import 'package:novelforge/data/repositories/recipe_source_repository.dart';
import 'package:novelforge/features/developer/developer_screen.dart';

import '../helpers.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets(
    'Developer → Recipes: learning switch, learned sites and sources',
    (tester) async {
      final container = ProviderContainer(
        overrides: testOverrides(
          recipeDownloader: (url) async => '{"novelforge_recipes": 1, "name": "Shared", "recipes": [{"hosts": ["read.test"], "pages": "div.strip"}]}',
        ),
      );
      addTearDown(container.dispose);
      await tester.runAsync(() async {
        final recipes = container.read(learnedRecipeRepositoryProvider);
        await recipes.observe('https://site.test/c/1', '{"pages":"div.strip"}');
        await recipes.observe('https://site.test/c/2', '{"pages":"div.strip"}');
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DeveloperScreen()),
        ),
      );
      await settle(tester);

      await tester.tap(find.text('Learn recipes from pages'));
      await settle(tester);
      final learning = await tester.runAsync(
        () => container
            .read(browserSettingsRepositoryProvider)
            .watchLearnRecipes()
            .first,
      );
      expect(learning, isTrue);

      expect(find.text('site.test'), findsOneWidget);
      expect(find.text('Pages · seen on 2 pages'), findsOneWidget);
      expect(find.text('Share learned recipes'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Add a recipe source'), 200);
      await tester.tap(find.text('Add a recipe source'));
      await settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'https://github.com/me/r/blob/main/r.json',
      );
      await tester.tap(find.text('Add'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await settle(tester);
      expect(find.text('Shared'), findsOneWidget);
      final recipe = await tester.runAsync(
        () => container
            .read(recipeSourceRepositoryProvider)
            .recipeFor('https://read.test/x'),
      );
      expect(recipe, {'pages': 'div.strip'});
    },
  );
}
