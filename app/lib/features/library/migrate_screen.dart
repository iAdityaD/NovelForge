import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/routes.dart';
import '../../core/url/search_engine.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/shortcut_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/site_avatar.dart';
import '../../ui/components/title_cover.dart';
import '../../ui/theme/tokens.dart';

/// Moving a library title to another site (UI_UX.md, Migrate). The user
/// finds the series on the new site, opens its series page and taps
/// Add to library → Migrate there; the folder, score, tags and progress
/// by chapter number come along. This screen starts that search.
class MigrateScreen extends ConsumerStatefulWidget {
  const MigrateScreen({required this.titleId, super.key});

  final int titleId;

  @override
  ConsumerState<MigrateScreen> createState() => _MigrateScreenState();
}

class _MigrateScreenState extends ConsumerState<MigrateScreen> {
  TextEditingController? _query;

  @override
  void dispose() {
    _query?.dispose();
    super.dispose();
  }

  void _open(String url) {
    ref.read(openUrlRequestsProvider.notifier).post(OpenUrlRequest(url));
    context.go(AppRoutes.browse);
  }

  @override
  Widget build(BuildContext context) {
    final title = ref.watch(libraryTitleProvider(widget.titleId)).value;
    if (title == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Migrate')),
        body: const SizedBox.shrink(),
      );
    }
    final query = _query ??= TextEditingController(text: title.name);
    final engine =
        ref.watch(searchEngineProvider).value ?? SearchEngine.duckDuckGo;
    final sites = [
      for (final shortcut
          in ref.watch(shortcutsProvider).value ?? const <Shortcut>[])
        if (shortcut.url.startsWith('http') &&
            !shortcut.url.contains(title.host))
          shortcut,
    ];
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Migrate')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.sm,
              Spacing.xl,
              0,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  height: 80,
                  child: TitleCover(title: title, width: 56),
                ),
                const SizedBox(width: Spacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        'Now on ${title.host}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionHeader('How it works'),
          const GroupedCard(
            children: [
              _Step(
                number: 1,
                title: 'Find the series on another site',
                detail: 'Search the web or open one of your sites below.',
              ),
              _Step(
                number: 2,
                title: 'Open its series page',
                detail: 'The page that lists all its chapters.',
              ),
              _Step(
                number: 3,
                title: 'Tap Add to library, then Migrate',
                detail:
                    'Pick this title. Folder, score, tags and progress by '
                    'chapter number move with it.',
              ),
            ],
          ),
          const SectionHeader('Search the web'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: TextField(
              controller: query,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Series name',
                helperText: 'Searches with ${engine.label}',
              ),
              onSubmitted: (text) => _search(engine, text),
            ),
          ),
          const SizedBox(height: Spacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: FilledButton.icon(
              onPressed: () => _search(engine, query.text),
              icon: const Icon(Icons.travel_explore_rounded),
              label: const Text('Search for this series'),
            ),
          ),
          const SectionHeader('Your sites'),
          if (sites.isEmpty)
            const EmptyState(
              icon: Icons.add_link_rounded,
              title: 'No other sites yet',
              message:
                  'Sites you pin to the Browse home page show up here, so '
                  'you can look for the series on them.',
            )
          else
            GroupedCard(
              children: [
                for (final site in sites)
                  ListTile(
                    leading: SiteAvatar(host: Uri.parse(site.url).host),
                    title: Text(site.title),
                    subtitle: Text(Uri.parse(site.url).host),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () => _open(site.url),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  void _search(SearchEngine engine, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _open('${engine.searchUrl}${Uri.encodeQueryComponent(trimmed)}');
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.detail,
  });

  final int number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: Text('$number'),
      ),
      title: Text(title),
      subtitle: Text(detail),
    );
  }
}
