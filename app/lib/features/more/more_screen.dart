import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/routes.dart';
import '../../ui/components/brand_mark.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// The More hub: grouped cards that lead to focused sub-screens.
/// Entries are listed now and enabled as their milestones land.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.sm,
              Spacing.xl,
              Spacing.sm,
            ),
            child: Row(
              children: [
                const BrandMark(size: 48),
                const SizedBox(width: Spacing.md),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Wordmark(fontSize: 20),
                    Text(
                      'A browser that reads with you',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SectionHeader('Your stuff'),
          GroupedCard(
            children: [
              _HubTile(
                icon: Icons.bookmark_outline_rounded,
                title: 'Bookmarks',
                subtitle: 'Pages you saved',
                onTap: () => context.go(AppRoutes.bookmarks),
              ),
            ],
          ),
          const SectionHeader('Reading'),
          const GroupedCard(
            children: [
              _HubTile(
                icon: Icons.rule_rounded,
                tint: IconTint.secondary,
                title: 'Site rules',
              ),
            ],
          ),
          const SectionHeader('App'),
          GroupedCard(
            children: [
              const _HubTile(
                icon: Icons.tune_rounded,
                tint: IconTint.neutral,
                title: 'Settings',
              ),
              _HubTile(
                icon: Icons.code_rounded,
                tint: IconTint.tertiary,
                title: 'Developer',
                subtitle: 'Analysis overlay and engine tools',
                onTap: () => context.go(AppRoutes.developer),
              ),
              const _HubTile(
                icon: Icons.info_outline_rounded,
                tint: IconTint.neutral,
                title: 'About',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.tint = IconTint.primary,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final IconTint tint;

  /// Null while the screen behind this entry is not built yet.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return ListTile(
      leading: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: TintedIcon(icon, tint: tint),
      ),
      title: Text(title),
      subtitle: Text(enabled ? (subtitle ?? '') : 'Coming soon'),
      trailing: enabled ? const Icon(Icons.chevron_right_rounded) : null,
      enabled: enabled,
      onTap: onTap,
    );
  }
}
