import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'site_avatar.dart';

/// Identity row at the top of a contextual sheet: the site's avatar, a
/// title and the full URL.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    required this.host,
    required this.title,
    required this.url,
    super.key,
  });

  final String host;
  final String title;
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xs,
        Spacing.xl,
        Spacing.lg,
      ),
      child: Row(
        children: [
          SiteAvatar(host: host, size: 44),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A large square-ish action for the quick row of a sheet: icon tile above a
/// short label. Four fit across a phone.
class SheetQuickAction extends StatelessWidget {
  const SheetQuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final enabled = onTap != null;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: Motion.medium,
                  curve: Motion.standard,
                  width: 56,
                  height: 48,
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.primaryContainer
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(Radii.card),
                  ),
                  child: Icon(
                    icon,
                    color: !enabled
                        ? colors.onSurface.withValues(alpha: 0.38)
                        : selected
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: enabled
                        ? colors.onSurface
                        : colors.onSurface.withValues(alpha: 0.38),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
