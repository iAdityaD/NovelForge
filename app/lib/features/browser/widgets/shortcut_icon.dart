import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../ui/components/site_icon.dart';
import '../state/home_tools.dart';

/// Icon for a shortcut URL: a tool's symbol, or the site's icon.
class ShortcutIcon extends StatelessWidget {
  const ShortcutIcon({required this.url, required this.icons, super.key});

  final String url;
  final Map<String, Uint8List> icons;

  @override
  Widget build(BuildContext context) {
    final tool = HomeTool.fromUrl(url);
    if (tool != null) {
      return Icon(
        tool.icon,
        size: 28,
        color: Theme.of(context).colorScheme.primary,
      );
    }
    final host = displayHost(url);
    return SiteIcon(host: host, png: icons[host] ?? icons['www.$host']);
  }
}
