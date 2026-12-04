import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/routes.dart';
import '../../core/url/search_engine.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/history_repository.dart';
import '../../data/repositories/reading_progress_repository.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/components/undo_snack_bar.dart';
import '../../ui/theme/tokens.dart';

/// Menu → Browser (UI_UX.md, Settings): the browser-wide choices in one
/// place. Per-site choices stay in the page menu.
class BrowserSettingsScreen extends ConsumerWidget {
  const BrowserSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.read(browserSettingsRepositoryProvider);
    final engine =
        ref.watch(searchEngineProvider).value ?? SearchEngine.duckDuckGo;
    final autoReader = ref.watch(autoReaderProvider).value ?? true;
    final recentLimit = ref.watch(recentReadLimitProvider).value ?? 10;
    final adBlock = ref.watch(adBlockProvider).value ?? true;

    return Scaffold(
      appBar: AppBar(title: const Text('Browser')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          const SectionHeader('Search'),
          GroupedCard(
            children: [
              ListTile(
                leading: const TintedIcon(Icons.search_rounded),
                title: const Text('Search engine'),
                subtitle: Text(engine.label),
                onTap: () async {
                  final chosen = await _choose<SearchEngine>(
                    context,
                    title: 'Search engine',
                    current: engine,
                    options: {
                      for (final option in SearchEngine.values)
                        option: option.label,
                    },
                  );
                  if (chosen != null) {
                    unawaited(settings.setSearchEngine(chosen));
                  }
                },
              ),
            ],
          ),
          const SectionHeader('Reading'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.auto_awesome_outlined,
                  tint: IconTint.tertiary,
                ),
                title: const Text('Auto reader mode'),
                subtitle: const Text(
                  'Open chapters in the reader when the engine is sure. '
                  'Sites can override this in the page menu.',
                ),
                value: autoReader,
                onChanged: (value) =>
                    unawaited(settings.setAutoReader(enabled: value)),
              ),
              ListTile(
                leading: const TintedIcon(
                  Icons.history_edu_rounded,
                  tint: IconTint.tertiary,
                ),
                title: const Text('Recently read on the home page'),
                subtitle: Text('Up to $recentLimit series'),
                onTap: () async {
                  final chosen = await _choose<int>(
                    context,
                    title: 'Recently read limit',
                    current: recentLimit,
                    options: {
                      for (final limit
                          in BrowserSettingsRepository.recentReadLimits)
                        limit: '$limit series',
                    },
                  );
                  if (chosen != null) {
                    unawaited(settings.setRecentReadLimit(chosen));
                  }
                },
              ),
            ],
          ),
          const SectionHeader('Blocking and fixes'),
          GroupedCard(
            children: [
              ListTile(
                leading: const TintedIcon(
                  Icons.shield_outlined,
                  tint: IconTint.secondary,
                ),
                title: const Text('Ad-blocker and redirects'),
                subtitle: Text(adBlock ? 'On' : 'Off'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(AppRoutes.adBlocker),
              ),
              ListTile(
                leading: const TintedIcon(
                  Icons.rule_rounded,
                  tint: IconTint.secondary,
                ),
                title: const Text('Site rules'),
                subtitle: const Text('Pages and buttons you fixed by hand'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(AppRoutes.siteRules),
              ),
            ],
          ),
          const SectionHeader('Clear'),
          GroupedCard(
            children: [
              ListTile(
                leading: const TintedIcon(
                  Icons.history_toggle_off_rounded,
                  tint: IconTint.neutral,
                ),
                title: const Text('Clear browsing history'),
                onTap: () async {
                  final repository = ref.read(historyRepositoryProvider);
                  final cleared = await repository.clear();
                  if (!context.mounted || cleared.isEmpty) return;
                  showUndoSnackBar(
                    context,
                    message: 'Browsing history cleared',
                    onUndo: () => unawaited(repository.restore(cleared)),
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(
                  Icons.auto_stories_outlined,
                  tint: IconTint.neutral,
                ),
                title: const Text('Clear recently read'),
                subtitle: const Text(
                  'Also forgets where you stopped in each chapter',
                ),
                onTap: () async {
                  final repository = ref.read(
                    readingProgressRepositoryProvider,
                  );
                  final cleared = await repository.clear();
                  if (!context.mounted || cleared.isEmpty) return;
                  showUndoSnackBar(
                    context,
                    message: 'Recently read cleared',
                    onUndo: () => unawaited(repository.restore(cleared)),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<T?> _choose<T>(
    BuildContext context, {
    required String title,
    required T current,
    required Map<T, String> options,
  }) => showDialog<T>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        RadioGroup<T>(
          groupValue: current,
          onChanged: (value) => Navigator.pop(context, value),
          child: Column(
            children: [
              for (final MapEntry(key: value, value: label) in options.entries)
                RadioListTile<T>(value: value, title: Text(label)),
            ],
          ),
        ),
      ],
    ),
  );
}
