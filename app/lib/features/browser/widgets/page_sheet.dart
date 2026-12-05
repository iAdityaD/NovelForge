import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../../../data/repositories/browser_settings_repository.dart';
import '../../../data/repositories/library_repository.dart';
import '../../../data/repositories/shortcut_repository.dart';
import '../../../data/repositories/site_rule_repository.dart';
import '../../../engine_host/adblock/blocked_log.dart';
import '../../../engine_host/dev_tools/dev_overlay_setting.dart';
import '../../../ui/components/section_header.dart';
import '../../../ui/components/sheet_header.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/theme/tokens.dart';
import '../state/bookmark_status.dart';
import '../state/browser_tab.dart';

/// Actions the page menu hands back to the browser screen.
enum PageAction {
  reload,
  stop,
  share,
  readerMode,
  openExternal,
  tabs,
  newTab,
  newPrivateTab,
  menu,
  engineDetails,
  fixPage,
  savePageForTesting,
  addToLibrary,
  addShortcut,
  openInLibrary,
  recentReadLimit,
  blockedList,
  adBlockSettings,
  clearHistory,
  clearRecentlyRead,
  clearSiteData,
}

/// The ⋮ page menu (UI_UX.md, Page menu): actions for this page, this
/// site's choices, the browser-wide switches and the clear rows. Switches
/// apply in place; everything else closes the sheet with a [PageAction].
Future<PageAction?> showPageSheet(
  BuildContext context,
  BrowserTab tab, {
  required int tabCount,
  required String? readerSummary,
  required ValueChanged<bool> onDesktopModeChanged,
  String? libraryName,
}) {
  return showModalBottomSheet<PageAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      maxChildSize: 0.95,
      builder: (context, scrollController) => _PageSheet(
        tab: tab,
        tabCount: tabCount,
        readerSummary: readerSummary,
        libraryName: libraryName,
        scrollController: scrollController,
        onDesktopModeChanged: onDesktopModeChanged,
      ),
    ),
  );
}

class _PageSheet extends ConsumerWidget {
  const _PageSheet({
    required this.tab,
    required this.tabCount,
    required this.readerSummary,
    required this.libraryName,
    required this.scrollController,
    required this.onDesktopModeChanged,
  });

  final BrowserTab tab;
  final int tabCount;

  /// "24 pages found", or null when the engine found nothing to read.
  final String? readerSummary;

  /// Series of this page, when the engine knows it.
  final String? libraryName;
  final ScrollController scrollController;
  final ValueChanged<bool> onDesktopModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = displayHost(tab.url);
    final bookmarked = ref.watch(isBookmarkedProvider(tab.url)).value ?? false;
    final settings = ref.read(browserSettingsRepositoryProvider);
    final globalAutoReader = ref.watch(autoReaderProvider).value ?? true;
    final siteAutoReader = ref.watch(effectiveAutoReaderProvider(host));
    final siteOverride = ref.watch(siteAutoReaderProvider(host)).value;
    final globalAdBlock = ref.watch(adBlockProvider).value ?? true;
    final siteAdBlock = ref.watch(siteAdBlockProvider(host)).value ?? true;
    final blocked = ref.watch(
      blockedLogProvider.select((logs) => logs[tab.id]),
    );
    void pop(PageAction action) => Navigator.pop(context, action);

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.only(
        bottom: Spacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        SheetHeader(
          host: host,
          title: tab.title.isEmpty ? host : tab.title,
          url: tab.url,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          child: Row(
            children: [
              SheetQuickAction(
                icon: tab.isLoading
                    ? Icons.close_rounded
                    : Icons.refresh_rounded,
                label: tab.isLoading ? 'Stop' : 'Reload',
                onTap: () =>
                    pop(tab.isLoading ? PageAction.stop : PageAction.reload),
              ),
              SheetQuickAction(
                icon: Icons.share_outlined,
                label: 'Share',
                onTap: () => pop(PageAction.share),
              ),
              SheetQuickAction(
                icon: bookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_outline_rounded,
                label: bookmarked ? 'Saved' : 'Bookmark',
                selected: bookmarked,
                onTap: () {
                  final repository = ref.read(bookmarkRepositoryProvider);
                  unawaited(
                    bookmarked
                        ? repository.remove(tab.url)
                        : repository.add(url: tab.url, title: tab.title),
                  );
                },
              ),
              SheetQuickAction(
                icon: Icons.link_rounded,
                label: 'Copy link',
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: tab.url));
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm),
        ListTile(
          leading: const TintedIcon(Icons.chrome_reader_mode_outlined),
          title: const Text('Open reader'),
          subtitle: Text(readerSummary ?? 'No chapter found on this page yet'),
          enabled: readerSummary != null,
          onTap: () => pop(PageAction.readerMode),
          trailing: readerSummary == null
              ? null
              : IconButton(
                  tooltip: 'What the engine found',
                  onPressed: () => pop(PageAction.engineDetails),
                  icon: const Icon(Icons.info_outline_rounded),
                ),
        ),
        Builder(
          builder: (context) {
            final rule = ref
                .watch(
                  siteRuleForHostProvider(SiteRuleRepository.hostOf(tab.url)),
                )
                .value;
            return ListTile(
              leading: const TintedIcon(
                Icons.build_outlined,
                tint: IconTint.secondary,
              ),
              title: const Text('Fix this page'),
              subtitle: Text(
                rule == null
                    ? 'Report an issue: pick the pages and buttons yourself'
                    : rule.stale
                    ? 'The site rule no longer matches. Pick again.'
                    : 'A site rule is on. Pick again to change it.',
              ),
              onTap: () => pop(PageAction.fixPage),
            );
          },
        ),
        if (ref.watch(devOverlayEnabledProvider) && tab.url.startsWith('http'))
          ListTile(
            leading: const TintedIcon(
              Icons.save_alt_rounded,
              tint: IconTint.neutral,
            ),
            title: const Text('Save page for testing'),
            subtitle: const Text(
              'Share this page as a file so the engine can be tested on it',
            ),
            onTap: () => pop(PageAction.savePageForTesting),
          ),
        if (libraryName != null && libraryName!.isNotEmpty)
          Builder(
            builder: (context) {
              final inLibrary =
                  ref
                      .watch(
                        libraryEntryProvider((host: host, name: libraryName!)),
                      )
                      .value !=
                  null;
              return ListTile(
                leading: TintedIcon(
                  inLibrary
                      ? Icons.library_add_check_rounded
                      : Icons.library_add_outlined,
                  tint: IconTint.tertiary,
                ),
                title: Text(inLibrary ? 'In your library' : 'Add to library'),
                subtitle: Text(libraryName!),
                onTap: () => pop(
                  inLibrary
                      ? PageAction.openInLibrary
                      : PageAction.addToLibrary,
                ),
              );
            },
          ),
        if (tab.url.startsWith('http'))
          Builder(
            builder: (context) {
              final added = (ref.watch(shortcutsProvider).value ?? const [])
                  .any((shortcut) => displayHost(shortcut.url) == host);
              return ListTile(
                leading: TintedIcon(
                  added ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  tint: IconTint.secondary,
                ),
                title: Text(added ? 'On your shortcuts' : 'Add to shortcuts'),
                subtitle: Text(
                  added ? '$host is on your home' : 'Pin $host to your home',
                ),
                enabled: !added,
                onTap: () => pop(PageAction.addShortcut),
              );
            },
          ),
        ListTile(
          leading: const TintedIcon(Icons.tab_rounded, tint: IconTint.neutral),
          title: const Text('Open tabs'),
          trailing: Text(
            '$tabCount',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          onTap: () => pop(PageAction.tabs),
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.open_in_new_rounded,
            tint: IconTint.secondary,
          ),
          title: const Text('Open in external browser'),
          onTap: () => pop(PageAction.openExternal),
        ),
        SwitchListTile(
          secondary: const TintedIcon(
            Icons.desktop_windows_outlined,
            tint: IconTint.secondary,
          ),
          title: const Text('Desktop site'),
          value: tab.desktopMode,
          onChanged: (value) {
            onDesktopModeChanged(value);
            Navigator.pop(context);
          },
        ),
        SectionHeader('On $host'),
        SwitchListTile(
          secondary: const TintedIcon(
            Icons.auto_awesome_outlined,
            tint: IconTint.tertiary,
          ),
          title: const Text('Auto reader mode'),
          subtitle: Text(
            siteOverride == null
                ? 'Follows the browser setting'
                : 'Set for this site',
          ),
          value: siteAutoReader,
          // Matching the browser setting clears the override, so a later
          // change of the browser setting applies here too.
          onChanged: (value) => unawaited(
            settings.setSiteAutoReader(
              host,
              enabled: value == globalAutoReader ? null : value,
            ),
          ),
        ),
        SwitchListTile(
          secondary: const TintedIcon(
            Icons.shield_outlined,
            tint: IconTint.secondary,
          ),
          title: const Text('Ad-blocker'),
          subtitle: Text(
            !globalAdBlock
                ? 'Off for every site'
                : siteAdBlock
                ? 'Blocking ads and trackers here'
                : 'Off on this site',
          ),
          value: globalAdBlock && siteAdBlock,
          // Turning it back on clears the override; the page reloads so the
          // change applies to everything on it.
          onChanged: globalAdBlock
              ? (value) {
                  unawaited(
                    settings.setSiteAdBlock(
                      host,
                      enabled: value ? null : false,
                    ),
                  );
                  pop(PageAction.reload);
                }
              : null,
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.filter_alt_outlined,
            tint: IconTint.secondary,
          ),
          title: const Text('Blocked on this page'),
          subtitle: Text(_blockedSummary(blocked)),
          trailing: Text(
            '${blocked?.total ?? 0}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          onTap: () => pop(PageAction.blockedList),
        ),
        const SectionHeader('Browser'),
        SwitchListTile(
          secondary: const TintedIcon(Icons.auto_awesome_rounded),
          title: const Text('Auto reader mode'),
          subtitle: const Text('Open the reader when a chapter is found'),
          value: globalAutoReader,
          onChanged: (value) =>
              unawaited(settings.setAutoReader(enabled: value)),
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.history_edu_rounded,
            tint: IconTint.tertiary,
          ),
          title: const Text('Recently read limit'),
          subtitle: const Text('Chapters listed on the home page'),
          trailing: Text(
            '${ref.watch(recentReadLimitProvider).value ?? 10}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          onTap: () => pop(PageAction.recentReadLimit),
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.block_rounded,
            tint: IconTint.secondary,
          ),
          title: const Text('Ad-blocker and redirects'),
          subtitle: Text(globalAdBlock ? 'On' : 'Off'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => pop(PageAction.adBlockSettings),
        ),
        const SectionHeader('More'),
        ListTile(
          leading: const TintedIcon(Icons.add_rounded, tint: IconTint.neutral),
          title: const Text('New tab'),
          onTap: () => pop(PageAction.newTab),
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.visibility_off_outlined,
            tint: IconTint.tertiary,
          ),
          title: const Text('New private tab'),
          onTap: () => pop(PageAction.newPrivateTab),
        ),
        ListTile(
          leading: const TintedIcon(Icons.menu_rounded, tint: IconTint.neutral),
          title: const Text('Menu'),
          subtitle: const Text('History, bookmarks, theme and tools'),
          onTap: () => pop(PageAction.menu),
        ),
        const SectionHeader('Clear'),
        ListTile(
          leading: const TintedIcon(
            Icons.history_rounded,
            tint: IconTint.neutral,
          ),
          title: const Text('Clear browsing history'),
          onTap: () => pop(PageAction.clearHistory),
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.auto_stories_outlined,
            tint: IconTint.neutral,
          ),
          title: const Text('Clear recently read'),
          subtitle: const Text('Forgets where you stopped in each chapter'),
          onTap: () => pop(PageAction.clearRecentlyRead),
        ),
        ListTile(
          leading: const TintedIcon(
            Icons.cleaning_services_outlined,
            tint: IconTint.neutral,
          ),
          title: const Text('Clear cache and site data'),
          subtitle: const Text('Signs you out of sites'),
          onTap: () => pop(PageAction.clearSiteData),
        ),
      ],
    );
  }
}

String _blockedSummary(TabBlockLog? log) {
  if (log == null || log.total == 0) return 'Nothing so far';
  final parts = [
    if (log.requestCount > 0)
      '${log.requestCount} ${log.requestCount == 1 ? 'request' : 'requests'}',
    if (log.navigations.isNotEmpty)
      '${log.navigations.length} '
          '${log.navigations.length == 1 ? 'redirect' : 'redirects'}',
  ];
  return parts.join(' · ');
}
