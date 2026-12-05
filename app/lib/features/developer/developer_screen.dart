import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/learned_recipe_repository.dart';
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
