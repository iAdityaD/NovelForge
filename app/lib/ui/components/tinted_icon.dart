import 'package:material_ui/material_ui.dart';

/// Which accent a [TintedIcon] uses.
enum IconTint { primary, secondary, tertiary, neutral }

/// An icon on a soft rounded tile of one of the palette's accents. Used as
/// the leading element of hub rows and settings rows.
class TintedIcon extends StatelessWidget {
  const TintedIcon(
    this.icon, {
    this.tint = IconTint.primary,
    this.size = 40,
    super.key,
  });

  final IconData icon;
  final IconTint tint;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch (tint) {
      IconTint.primary => (colors.primaryContainer, colors.onPrimaryContainer),
      IconTint.secondary => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      IconTint.tertiary => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      IconTint.neutral => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, size: size * 0.52, color: foreground),
    );
  }
}
