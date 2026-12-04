import 'package:material_ui/material_ui.dart';

import 'tinted_icon.dart';

/// A disabled row for a feature that is planned but not built yet.
class SoonRow extends StatelessWidget {
  const SoonRow({
    required this.icon,
    required this.title,
    this.tint = IconTint.primary,
    this.subtitle = 'Coming soon',
    super.key,
  });

  final IconData icon;
  final IconTint tint;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Opacity(opacity: 0.5, child: TintedIcon(icon, tint: tint)),
      title: Text(title),
      subtitle: Text(subtitle),
      enabled: false,
    );
  }
}
