import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// Corner badge on a [ShortcutTile] while editing.
enum ShortcutBadge { none, add, remove }

/// A home shortcut: a soft square with an icon and a label under it.
class ShortcutTile extends StatelessWidget {
  const ShortcutTile({
    required this.icon,
    required this.label,
    this.onTap,
    this.onLongPress,
    this.badge = ShortcutBadge.none,
    this.highlighted = false,
    super.key,
  });

  static const double tileSize = 64;
  static const double width = 80;

  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ShortcutBadge badge;

  /// Drawn with an accent outline (drop target while reordering).
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final badgeLabel = switch (badge) {
      ShortcutBadge.add => 'Add $label',
      ShortcutBadge.remove => 'Remove $label',
      ShortcutBadge.none => label,
    };

    return Semantics(
      button: true,
      label: badgeLabel,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: tileSize + Spacing.md,
                  height: tileSize + Spacing.xs,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      AnimatedContainer(
                        duration: Motion.short,
                        width: tileSize,
                        height: tileSize,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(Radii.card + 2),
                          border: Border.all(
                            color: highlighted
                                ? colors.primary
                                : colors.outlineVariant.withValues(alpha: 0.5),
                            width: highlighted ? 2 : 1,
                          ),
                        ),
                        child: icon,
                      ),
                      if (badge != ShortcutBadge.none)
                        Positioned(
                          top: -Spacing.xs,
                          right: 0,
                          child: _Badge(badge: badge),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.xs + Spacing.xxs),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(height: 1.25),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.badge});

  final ShortcutBadge badge;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final remove = badge == ShortcutBadge.remove;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: remove ? colors.error : colors.primary,
        border: Border.all(color: colors.surface, width: 2),
      ),
      child: Icon(
        remove ? Icons.remove_rounded : Icons.add_rounded,
        size: 16,
        color: remove ? colors.onError : colors.onPrimary,
      ),
    );
  }
}
