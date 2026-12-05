import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format/relative_time.dart';
import '../../data/db/app_database.dart';
import '../../data/recipes/recipe_file.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/learned_recipe_repository.dart';
import '../../data/repositories/recipe_source_repository.dart';
import '../../engine_host/bridge/engine_models.dart';
import '../../engine_host/dev_tools/dev_overlay_setting.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/site_avatar.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// Developer tools for checking what the engine sees on a page.
class DeveloperScreen extends ConsumerWidget {
  const DeveloperScreen({super.key});

  /// Shares the recipes in use as a recipe file (§7.3), for another phone
  /// or a recipe source on GitHub.
  static Future<void> _shareLearned(List<LearnedRecipeRow> rows) async {
    final recipes = {
      for (final row in rows)
        if (LearnedRecipe.fromSaved(row.active) case final recipe?)
          row.host: recipe.toWire(),
    };
    const name = 'novelforge-recipes.json';
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(
              writeRecipeFile(recipes, name: 'Learned by NovelForge'),
            ),
            mimeType: 'application/json',
            name: name,
          ),
        ],
        fileNameOverrides: const [name],
        subject: 'NovelForge recipes',
      ),
    );
  }

  static Future<void> _addSource(BuildContext context, WidgetRef ref) async {
    final address = await showDialog<String>(
      context: context,
      builder: (context) => const _AddSourceDialog(),
    );
    if (address == null || address.trim().isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref.read(recipeSourceRepositoryProvider).add(address);
    messenger.showSnackBar(
      SnackBar(content: Text(error ?? 'Recipe source added')),
    );
  }

  static const _legend = [
    (Color(0xFF1FA89A), 'Page', 'Kept as a chapter page, with its number'),
    (Color(0xFFF2A30F), 'Uncertain', 'Kept, but it does not match the others'),
    (Color(0xFFE5484D), 'Dropped', 'Left out, with the reason'),
    (Color(0xFF8E5CF6), 'Pending', 'Still waiting for its real image'),
    (Color(0xFF8F8984), 'Outside', 'Not in the chapter area'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overlay = ref.watch(devOverlayEnabledProvider);
    final learning = ref.watch(learnRecipesProvider).value ?? false;
    final learned =
        ref.watch(learnedRecipesProvider).value ?? const <LearnedRecipeRow>[];
    final sources =
        ref.watch(recipeSourcesProvider).value ?? const <RecipeSourceRow>[];
    final shareable = learned.where((row) => row.active != null).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Developer')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          const SectionHeader('Engine'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.layers_outlined,
                  tint: IconTint.tertiary,
                ),
                title: const Text('Analysis overlay'),
                subtitle: const Text(
                  'Outline every image on pages with what the engine decided',
                ),
                value: overlay,
                onChanged: (enabled) => ref
                    .read(devOverlayEnabledProvider.notifier)
                    .set(enabled: enabled),
              ),
              const ListTile(
                leading: TintedIcon(
                  Icons.save_alt_rounded,
                  tint: IconTint.neutral,
                ),
                title: Text('Save page for testing'),
                subtitle: Text(
                  'While the overlay is on, the page menu can share a copy '
                  'of the page as a file. Scroll to the end of a chapter '
                  'first so every image has loaded.',
                ),
              ),
            ],
          ),
          const SectionHeader('Recipes'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.auto_fix_high_rounded,
                  tint: IconTint.primary,
                ),
                title: const Text('Learn recipes from pages'),
                subtitle: const Text(
                  'When the engine is sure about a page, it notes where that '
                  'site keeps its pages, next and previous links and chapter '
                  'list, and uses them where it is unsure. Only pages you '
                  'open, never private tabs, and nothing leaves the phone.',
                ),
                value: learning,
                onChanged: (enabled) => unawaited(
                  ref
                      .read(browserSettingsRepositoryProvider)
                      .setLearnRecipes(enabled: enabled),
                ),
              ),
              for (final row in learned) _LearnedRow(row: row),
              if (shareable.isNotEmpty)
                ListTile(
                  leading: const TintedIcon(
                    Icons.ios_share_rounded,
                    tint: IconTint.secondary,
                  ),
                  title: const Text('Share learned recipes'),
                  subtitle: Text(
                    '${shareable.length} '
                    '${shareable.length == 1 ? 'site' : 'sites'} as one file. '
                    'Put it on GitHub to use it as a recipe source.',
                  ),
                  onTap: () => unawaited(_shareLearned(shareable)),
                ),
              if (learned.isNotEmpty)
                ListTile(
                  leading: const TintedIcon(
                    Icons.delete_sweep_outlined,
                    tint: IconTint.neutral,
                  ),
                  title: const Text('Forget all learned recipes'),
                  onTap: () => unawaited(
                    ref.read(learnedRecipeRepositoryProvider).clear(),
                  ),
                ),
            ],
          ),
          const SectionHeader('Recipe sources'),
          GroupedCard(
            children: [
              for (final source in sources) _SourceRow(source: source),
              ListTile(
                leading: const TintedIcon(
                  Icons.add_link_rounded,
                  tint: IconTint.primary,
                ),
                title: const Text('Add a recipe source'),
                subtitle: const Text(
                  'The address of a recipe file, like one on GitHub. It is '
                  'downloaded only now and when you tap it to update.',
                ),
                onTap: () => unawaited(_addSource(context, ref)),
              ),
            ],
          ),
          const SectionHeader('Overlay colours'),
          GroupedCard(
            children: [
              for (final (color, title, description) in _legend)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.sm + 4),
                      border: Border.all(color: color, width: 3),
                    ),
                  ),
                  title: Text(title),
                  subtitle: Text(description),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: Text(
              'The overlay is drawn inside the page and never sends anything '
              'anywhere. Turn it off to browse normally.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One site's learned recipe: what it covers, and whether it is in use yet.
class _LearnedRow extends ConsumerWidget {
  const _LearnedRow({required this.row});

  final LearnedRecipeRow row;

  static String describe(LearnedRecipe? recipe) => [
    if (recipe?.pages != null) 'Pages',
    if (recipe?.next != null) 'Next',
    if (recipe?.prev != null) 'Previous',
    if (recipe?.chapters != null) 'Chapter list',
  ].join(' · ');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = LearnedRecipe.fromSaved(row.active);
    final candidate = LearnedRecipe.fromSaved(row.candidate);
    final status = active == null
        ? 'Learning: ${describe(candidate)}'
        : candidate == null
        ? '${describe(active)} · seen on ${row.confirmations} pages'
        : '${describe(active)} · the site may have changed, relearning';
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(
        start: Spacing.xl,
        end: Spacing.sm,
      ),
      leading: SiteAvatar(host: row.host),
      title: Text(row.host, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(status),
      trailing: IconButton(
        tooltip: 'Forget recipe for ${row.host}',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => unawaited(
          ref.read(learnedRecipeRepositoryProvider).remove(row.host),
        ),
      ),
    );
  }
}

/// One recipe source: its name, how many recipes, and when it was updated.
/// Tap to update, ✕ to remove.
class _SourceRow extends ConsumerWidget {
  const _SourceRow({required this.source});

  final RecipeSourceRow source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.read(recipeSourceRepositoryProvider);
    final updated = source.updatedAt;
    final status = [
      '${source.recipeCount} ${source.recipeCount == 1 ? 'recipe' : 'recipes'}',
      if (updated != null) 'updated ${relativeTime(updated, DateTime.now())}',
      if (source.error != null) 'last update failed: ${source.error}',
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(
        start: Spacing.xl,
        end: Spacing.sm,
      ),
      leading: const TintedIcon(Icons.cloud_download_outlined),
      title: Text(
        source.name ?? Uri.parse(source.url).host,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(status),
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        final error = await repository.update(source.url);
        messenger.showSnackBar(
          SnackBar(content: Text(error ?? 'Recipe source updated')),
        );
      },
      trailing: IconButton(
        tooltip: 'Remove recipe source',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => unawaited(repository.remove(source.url)),
      ),
    );
  }
}

class _AddSourceDialog extends StatefulWidget {
  const _AddSourceDialog();

  @override
  State<_AddSourceDialog> createState() => _AddSourceDialogState();
}

class _AddSourceDialogState extends State<_AddSourceDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a recipe source'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          hintText: 'https://github.com/…/recipes.json',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _text.text),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
