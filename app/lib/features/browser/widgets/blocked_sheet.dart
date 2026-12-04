import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../engine_host/adblock/blocked_log.dart';
import '../../../ui/components/section_header.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/theme/tokens.dart';

/// What the ad-blocker and the redirect guard stopped on this page, newest
/// first. Redirects can be allowed from here.
Future<void> showBlockedSheet(
  BuildContext context, {
  required String tabId,
  required String host,
  required void Function(BlockedNavigation navigation) onAllow,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.7,
    maxChildSize: 0.95,
    builder: (context, scrollController) => _BlockedSheet(
      tabId: tabId,
      host: host,
      onAllow: onAllow,
      scrollController: scrollController,
    ),
  ),
);

class _BlockedSheet extends ConsumerWidget {
  const _BlockedSheet({
    required this.tabId,
    required this.host,
    required this.onAllow,
    required this.scrollController,
  });

  final String tabId;
  final String host;
  final void Function(BlockedNavigation navigation) onAllow;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final log =
        ref.watch(blockedLogProvider.select((logs) => logs[tabId])) ??
        const TabBlockLog();
    final requests = log.requests.reversed.toList();
    final navigations = log.navigations.reversed.toList();

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.only(
        bottom: Spacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            0,
            Spacing.xl,
            Spacing.sm,
          ),
          child: Text('Blocked on $host', style: theme.textTheme.titleLarge),
        ),
        if (log.total == 0)
          Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: Text(
              'Nothing blocked on this page so far.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        if (navigations.isNotEmpty) ...[
          const SectionHeader('Redirects and new windows'),
          for (final navigation in navigations)
            ListTile(
              leading: const TintedIcon(
                Icons.alt_route_rounded,
                tint: IconTint.secondary,
              ),
              title: Text(displayHost(navigation.to.toString())),
              subtitle: Text(navigation.reason.label),
              trailing: TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  onAllow(navigation);
                },
                child: const Text('Allow'),
              ),
            ),
        ],
        if (requests.isNotEmpty) ...[
          SectionHeader(
            log.requestCount > requests.length
                ? 'Requests · latest ${requests.length} of ${log.requestCount}'
                : 'Requests · ${log.requestCount}',
          ),
          for (final request in requests)
            ListTile(
              dense: true,
              title: Text(
                request.url.host,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${request.type.label} · ${_pathOf(request.url)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onLongPress: () => unawaited(
                Clipboard.setData(ClipboardData(text: request.url.toString())),
              ),
            ),
        ],
      ],
    );
  }

  static String _pathOf(Uri url) {
    final path = url.path.isEmpty ? '/' : url.path;
    return url.hasQuery ? '$path?…' : path;
  }
}
