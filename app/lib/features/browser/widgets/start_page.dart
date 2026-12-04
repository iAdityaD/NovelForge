import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/relative_time.dart';
import '../../../core/library/library_status.dart';
import '../../../core/navigation/library_hooks.dart';
import '../../../core/navigation/routes.dart';
import '../../../data/db/app_database.dart';
import '../../../data/repositories/reading_progress_repository.dart';
import '../../../data/repositories/shortcut_repository.dart';
import '../../../data/repositories/site_icon_repository.dart';
import '../../../ui/components/brand_mark.dart';
import '../../../ui/components/section_header.dart';
import '../../../ui/components/shortcut_tile.dart';
import '../../../ui/components/site_icon.dart';
import '../../../ui/theme/tokens.dart';
import '../state/home_tools.dart';
import '../state/recent_sites.dart';
import 'shortcut_icon.dart';

/// The home page a new tab shows: search pill with the tabs and menu
/// buttons, the user's shortcuts, and recently visited pages.
class StartPage extends ConsumerWidget {
  const StartPage({
    required this.isPrivate,
    required this.tabCount,
    required this.onSearchTap,
    required this.onTabsTap,
    required this.onMenuTap,
    required this.onEditShortcuts,
    this.onSiteTap,
    this.onReadingTap,
    super.key,
  });

  final bool isPrivate;
  final int tabCount;
  final VoidCallback onSearchTap;
  final VoidCallback onTabsTap;
  final VoidCallback onMenuTap;
  final VoidCallback onEditShortcuts;
  final ValueChanged<String>? onSiteTap;

  /// A "Recently read" chapter: open it and continue in the reader.
  final ValueChanged<String>? onReadingTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        _HomeTopBar(
          tabCount: tabCount,
          isPrivate: isPrivate,
          onSearchTap: onSearchTap,
          onTabsTap: onTabsTap,
          onMenuTap: onMenuTap,
        ),
        Expanded(
          child: _Entrance(
            child: isPrivate
                ? const _PrivateIntro()
                : _HomeTabs(
                    hooks: ref.watch(libraryHooksProvider),
                    home: _HomeContent(
                      onSiteTap: onSiteTap,
                      onReadingTap: onReadingTap,
                      onEditShortcuts: onEditShortcuts,
                    ),
                    onOpen: (url, {openReader = false}) => openReader
                        ? onReadingTap?.call(url)
                        : onSiteTap?.call(url),
                  ),
          ),
        ),
      ],
    );
  }
}

class _HomeTopBar extends StatelessWidget {
  const _HomeTopBar({
    required this.tabCount,
    required this.isPrivate,
    required this.onSearchTap,
    required this.onTabsTap,
    required this.onMenuTap,
  });

  final int tabCount;
  final bool isPrivate;
  final VoidCallback onSearchTap;
  final VoidCallback onTabsTap;
  final VoidCallback onMenuTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.xs,
        Spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Search or type a web address',
              excludeSemantics: true,
              child: Material(
                color: colors.surfaceContainerHigh,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onSearchTap,
                  child: SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        const SizedBox(width: Spacing.lg),
                        Icon(
                          isPrivate
                              ? Icons.visibility_off_outlined
                              : Icons.search_rounded,
                          color: colors.primary,
                        ),
                        const SizedBox(width: Spacing.md),
                        Expanded(
                          child: Text(
                            'Search or type a web address',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '$tabCount open tabs',
            onPressed: onTabsTap,
            icon: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(
                  color: isPrivate ? colors.primary : colors.onSurface,
                  width: 1.8,
                ),
                borderRadius: BorderRadius.circular(Radii.sm - 1),
              ),
              child: Text(
                tabCount > 99 ? '99+' : '$tabCount',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isPrivate ? colors.primary : colors.onSurface,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Menu',
            onPressed: onMenuTap,
            icon: const Icon(Icons.menu_rounded),
          ),
        ],
      ),
    );
  }
}

/// Home · Reading · Paused · Plan · Completed, swipeable (UI_UX.md, Home).
class _HomeTabs extends StatelessWidget {
  const _HomeTabs({
    required this.hooks,
    required this.home,
    required this.onOpen,
  });

  final LibraryHooks? hooks;
  final Widget home;
  final OpenLibraryUrl onOpen;

  @override
  Widget build(BuildContext context) {
    final hooks = this.hooks;
    if (hooks == null) return home;
    return DefaultTabController(
      length: LibraryStatus.values.length + 1,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            tabs: [
              const Tab(text: 'Home'),
              for (final status in LibraryStatus.values)
                Tab(text: status.tabLabel),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                home,
                for (final status in LibraryStatus.values)
                  hooks.shelf(status, onOpen),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeContent extends ConsumerWidget {
  const _HomeContent({
    required this.onSiteTap,
    required this.onReadingTap,
    required this.onEditShortcuts,
  });

  final ValueChanged<String>? onSiteTap;
  final ValueChanged<String>? onReadingTap;
  final VoidCallback onEditShortcuts;

  void _open(BuildContext context, Shortcut shortcut) {
    final tool = HomeTool.fromUrl(shortcut.url);
    if (tool != null) {
      context.push(tool.route);
    } else {
      onSiteTap?.call(shortcut.url);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shortcuts = ref.watch(shortcutsProvider).value ?? const <Shortcut>[];
    final icons = ref.watch(siteIconsProvider).value ?? const {};
    final recent = ref.watch(recentSitesProvider).value ?? const <RecentSite>[];
    final reading =
        ref.watch(recentlyReadProvider).value ?? const <ReadingProgressEntry>[];
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.only(bottom: Spacing.xxl),
      children: [
        SectionHeader(
          'Shortcuts',
          trailing: shortcuts.isEmpty
              ? null
              : TextButton(
                  onPressed: onEditShortcuts,
                  child: const Text('Edit'),
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth / ShortcutTile.width)
                  .floor()
                  .clamp(4, 8);
              final spacing =
                  (constraints.maxWidth - columns * ShortcutTile.width) /
                  (columns - 1);
              return Wrap(
                spacing: spacing.clamp(0, 48),
                runSpacing: Spacing.md,
                children: [
                  for (final shortcut in shortcuts)
                    ShortcutTile(
                      icon: ShortcutIcon(url: shortcut.url, icons: icons),
                      label: shortcut.title,
                      onTap: () => _open(context, shortcut),
                      onLongPress: onEditShortcuts,
                    ),
                  ShortcutTile(
                    icon: Icon(
                      Icons.add_rounded,
                      size: 30,
                      color: colors.primary,
                    ),
                    label: shortcuts.isEmpty ? 'Add site' : 'Add',
                    onTap: onEditShortcuts,
                  ),
                ],
              );
            },
          ),
        ),
        if (shortcuts.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.sm,
              Spacing.xl,
              0,
            ),
            child: Text(
              'Pin the sites you read so they are one tap away.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        if (reading.isNotEmpty) ...[
          const SectionHeader('Recently read'),
          for (final entry in reading)
            _RecentlyReadTile(
              entry: entry,
              icon: icons[entry.host],
              now: now,
              onTap: () => onReadingTap?.call(entry.chapterUrl),
            ),
        ],
        if (recent.isNotEmpty) ...[
          SectionHeader(
            'Recently visited',
            trailing: IconButton(
              tooltip: 'History',
              onPressed: () => context.push(AppRoutes.history),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ),
          for (final site in recent)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Spacing.xl,
              ),
              leading: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(Radii.card - 2),
                ),
                child: SiteIcon(
                  host: site.host,
                  png: icons[site.host],
                  size: 28,
                ),
              ),
              title: Text(
                site.title.isEmpty ? site.host : site.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(site.host, maxLines: 1),
              trailing: Text(
                relativeTime(site.visitedAt, now),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              onTap: () => onSiteTap?.call(site.url),
            ),
        ],
      ],
    );
  }
}

class _RecentlyReadTile extends StatelessWidget {
  const _RecentlyReadTile({
    required this.entry,
    required this.icon,
    required this.now,
    required this.onTap,
  });

  final ReadingProgressEntry entry;
  final Uint8List? icon;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = entry.titleName.isEmpty ? entry.host : entry.titleName;
    final chapter = entry.chapterLabel.isEmpty ? 'Chapter' : entry.chapterLabel;
    final progress = entry.pageCount <= 1
        ? 1.0
        : (entry.pageIndex + 1) / entry.pageCount;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xl,
          vertical: Spacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(Radii.card - 2),
              ),
              child: SiteIcon(host: entry.host, png: icon, size: 28),
            ),
            const SizedBox(width: Spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: Spacing.xxs),
                  Text(
                    '$chapter · page ${entry.pageIndex + 1} of '
                    '${entry.pageCount} · ${relativeTime(entry.updatedAt, now)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.pill),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.md),
            Icon(Icons.play_arrow_rounded, color: colors.primary),
          ],
        ),
      ),
    );
  }
}

class _PrivateIntro extends StatelessWidget {
  const _PrivateIntro();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 76, isPrivate: true),
              const SizedBox(height: Spacing.lg),
              Text('Private tab', style: theme.textTheme.headlineSmall),
              const SizedBox(height: Spacing.sm),
              Text(
                'Pages you open here are not saved to history and this tab '
                'is not restored. Cookies are still shared with normal tabs.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades and lifts its child in once, when the home first appears.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.long),
      curve: Motion.emphasized,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 16),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
