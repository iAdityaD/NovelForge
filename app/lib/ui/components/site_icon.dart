import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'site_avatar.dart';

/// A site's own icon when the browser has one, otherwise its monogram.
/// Icons are decoded at display size.
class SiteIcon extends StatelessWidget {
  const SiteIcon({required this.host, this.png, this.size = 32, super.key});

  final String host;
  final Uint8List? png;
  final double size;

  @override
  Widget build(BuildContext context) {
    final png = this.png;
    final fallback = SiteAvatar(host: host, size: size);
    if (png == null) return fallback;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.memory(
        png,
        width: size,
        height: size,
        cacheWidth: pixels,
        cacheHeight: pixels,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    );
  }
}
