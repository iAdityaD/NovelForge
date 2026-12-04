import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../../../ui/components/section_header.dart';
import '../state/bookmark_status.dart';
import '../state/browser_tab.dart';

/// Actions the page sheet hands back to the browser screen.
enum PageAction { reload, stop, forward, newTab, newPrivateTab }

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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasPage) ...[
              ListTile(
                title: Text(
                  tab.title.isEmpty ? displayHost(tab.url) : tab.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  tab.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SectionHeader('Page'),
              ListTile(
                leading: Icon(tab.isLoading ? Icons.close : Icons.refresh),
                title: Text(tab.isLoading ? 'Stop loading' : 'Reload'),
                onTap: () => Navigator.pop(
                  context,
                  tab.isLoading ? PageAction.stop : PageAction.reload,
                ),
              ),
              if (tab.canGoForward)
                ListTile(
                  leading: const Icon(Icons.arrow_forward),
                  title: const Text('Forward'),
                  onTap: () => Navigator.pop(context, PageAction.forward),
                ),
              ListTile(
                leading: Icon(
                  bookmarked ? Icons.bookmark : Icons.bookmark_outline,
                ),
                title: Text(bookmarked ? 'Remove bookmark' : 'Bookmark'),
                onTap: () {
                  final repository = ref.read(bookmarkRepositoryProvider);
                  unawaited(
                    bookmarked
                        ? repository.remove(tab.url)
                        : repository.add(url: tab.url, title: tab.title),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Copy link'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: tab.url));
                  if (context.mounted) Navigator.pop(context);
                },
              ),
              const SectionHeader('This tab'),
              SwitchListTile(
                secondary: const Icon(Icons.desktop_windows_outlined),
                title: const Text('Desktop site'),
                subtitle: const Text('Ask sites for their desktop layout'),
                value: tab.desktopMode,
                onChanged: (value) {
                  onDesktopModeChanged(value);
                  Navigator.pop(context);
                },
              ),
            ],
            const SectionHeader('New'),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New tab'),
              onTap: () => Navigator.pop(context, PageAction.newTab),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('New private tab'),
              onTap: () => Navigator.pop(context, PageAction.newPrivateTab),
            ),
          ],
        ),
      ),
    );
  }
}
