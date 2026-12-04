import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../../../ui/components/sheet_header.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/theme/tokens.dart';
import '../state/bookmark_status.dart';
import '../state/browser_tab.dart';

/// Actions the page sheet hands back to the browser screen.
enum PageAction { reload, stop, forward, newTab, newPrivateTab, menu }

/// Contextual options for the current page (UI_UX.md, Page sheet).
Future<PageAction?> showPageSheet(
  BuildContext context,
  BrowserTab tab, {
  required ValueChanged<bool> onDesktopModeChanged,
}) {
  return showModalBottomSheet<PageAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _PageSheet(tab: tab, onDesktopModeChanged: onDesktopModeChanged),
  );
}

class _PageSheet extends ConsumerWidget {
  const _PageSheet({required this.tab, required this.onDesktopModeChanged});

  final BrowserTab tab;
  final ValueChanged<bool> onDesktopModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasPage = !tab.isStartPage;
    final bookmarked =
        hasPage && (ref.watch(isBookmarkedProvider(tab.url)).value ?? false);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Spacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasPage) ...[
              SheetHeader(
                host: displayHost(tab.url),
                title: tab.title.isEmpty ? displayHost(tab.url) : tab.title,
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
                      label: tab.isLoading ? 'Stop loading' : 'Reload',
                      onTap: () => Navigator.pop(
                        context,
                        tab.isLoading ? PageAction.stop : PageAction.reload,
                      ),
                    ),
                    SheetQuickAction(
                      icon: Icons.arrow_forward_rounded,
                      label: 'Forward',
                      onTap: tab.canGoForward
                          ? () => Navigator.pop(context, PageAction.forward)
                          : null,
                    ),
                    SheetQuickAction(
                      icon: bookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_outline_rounded,
                      label: bookmarked ? 'Bookmarked' : 'Bookmark',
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
              const Divider(indent: Spacing.xl, endIndent: Spacing.xl),
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.desktop_windows_outlined,
                  tint: IconTint.secondary,
                ),
                title: const Text('Desktop site'),
                subtitle: const Text('Ask sites for their desktop layout'),
                value: tab.desktopMode,
                onChanged: (value) {
                  onDesktopModeChanged(value);
                  Navigator.pop(context);
                },
              ),
            ],
            ListTile(
              leading: const TintedIcon(Icons.add_rounded),
              title: const Text('New tab'),
              onTap: () => Navigator.pop(context, PageAction.newTab),
            ),
            ListTile(
              leading: const TintedIcon(
                Icons.visibility_off_outlined,
                tint: IconTint.tertiary,
              ),
              title: const Text('New private tab'),
              subtitle: const Text('Leaves no history on this device'),
              onTap: () => Navigator.pop(context, PageAction.newPrivateTab),
            ),
            ListTile(
              leading: const TintedIcon(
                Icons.menu_rounded,
                tint: IconTint.neutral,
              ),
              title: const Text('Menu'),
              subtitle: const Text('History, bookmarks, theme and tools'),
              onTap: () => Navigator.pop(context, PageAction.menu),
            ),
          ],
        ),
      ),
    );
  }
}
