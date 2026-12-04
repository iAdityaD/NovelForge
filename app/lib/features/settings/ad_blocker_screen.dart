import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/relative_time.dart';
import '../../core/navigation/routes.dart';
import '../../data/repositories/ad_block_repository.dart';
import '../../data/repositories/browser_settings_repository.dart';
import '../../engine_host/adblock/ad_blocker.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// Ad-blocker settings: the switches, the filter lists and the sites where
/// the user turned it off.
class AdBlockerScreen extends ConsumerWidget {
  const AdBlockerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.read(browserSettingsRepositoryProvider);
    final adBlock = ref.watch(adBlockProvider).value ?? true;
    final blockRedirects = ref.watch(blockRedirectsProvider).value ?? true;
    final lists = ref.watch(filterListsProvider).value ?? const [];
    final offHosts =
        (ref.watch(adBlockOffHostsProvider).value ?? const {}).toList()..sort();
    final blocker = ref.watch(adBlockerProvider);
    final notifier = ref.read(adBlockerProvider.notifier);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('Ad-blocker')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          const SizedBox(height: Spacing.sm),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(Icons.block_rounded),
                title: const Text('Block ads and trackers'),
                subtitle: const Text('On every site, unless you turn it off'),
                value: adBlock,
                onChanged: (value) {
                  unawaited(settings.setAdBlock(enabled: value));
                  if (value) unawaited(notifier.start());
                },
              ),
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.alt_route_rounded,
                  tint: IconTint.secondary,
                ),
                title: const Text('Stop redirects to other sites'),
                subtitle: const Text(
                  'And new windows, unless you tapped Allow before',
                ),
                value: blockRedirects,
                onChanged: (value) =>
                    unawaited(settings.setBlockRedirects(enabled: value)),
              ),
              ListTile(
                leading: const TintedIcon(
                  Icons.rule_rounded,
                  tint: IconTint.neutral,
                ),
                title: const Text('Allowed and blocked redirects'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(context.push(AppRoutes.redirects)),
              ),
            ],
          ),
          const SectionHeader('Filter lists'),
          GroupedCard(
            children: [
              for (final list in lists)
                SwitchListTile(
                  secondary: const TintedIcon(
                    Icons.list_alt_rounded,
                    tint: IconTint.tertiary,
                  ),
                  title: Text(
                    '${list.source.name} · ${list.source.description}',
                  ),
                  subtitle: Text(
                    !list.downloaded
                        ? 'Not downloaded yet'
                        : 'Updated ${relativeTime(list.updatedAt!, now)}',
                  ),
                  value: list.enabled,
                  onChanged: adBlock
                      ? (value) => unawaited(
                          _setListEnabled(ref, list.source.id, enabled: value),
                        )
                      : null,
                ),
              ListTile(
                leading: const TintedIcon(
                  Icons.sync_rounded,
                  tint: IconTint.neutral,
                ),
                title: const Text('Update lists now'),
                subtitle: Text(
                  blocker.updating
                      ? 'Updating…'
                      : blocker.lastError ?? 'Checked once a week on its own',
                ),
                trailing: blocker.updating
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                enabled: adBlock && !blocker.updating,
                onTap: () => unawaited(notifier.updateLists(force: true)),
              ),
            ],
          ),
          const SectionHeader('Off on these sites'),
          if (offHosts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Text(
                'None. Turn the ad-blocker off for a site from its page menu '
                'if blocking breaks it.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            GroupedCard(
              children: [
                for (final host in offHosts)
                  ListTile(
                    leading: const TintedIcon(
                      Icons.public_rounded,
                      tint: IconTint.neutral,
                    ),
                    title: Text(host),
                    trailing: IconButton(
                      tooltip: 'Block ads on $host again',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => unawaited(
                        settings.setSiteAdBlock(host, enabled: null),
                      ),
                    ),
                  ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: Text(
              'Lists are downloaded from easylist.to and used on this phone. '
              'Nothing about the pages you visit is sent anywhere. Images '
              'from the site you are reading are never blocked.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setListEnabled(
    WidgetRef ref,
    String id, {
    required bool enabled,
  }) async {
    await ref.read(adBlockRepositoryProvider).setEnabled(id, enabled: enabled);
    final blocker = ref.read(adBlockerProvider.notifier);
    await blocker.reload();
    if (enabled) await blocker.updateLists();
  }
}
