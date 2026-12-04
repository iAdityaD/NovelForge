import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// A site's monogram on a tile whose hue comes from its host, so the same
/// site always looks the same in tabs, history and bookmarks without
/// fetching favicons (no extra network calls, CLAUDE.md rule 10).
class SiteAvatar extends StatelessWidget {
  const SiteAvatar({required this.host, this.size = Sizes.avatar, super.key});

  final String host;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hue = hueForHost(host);
    final background = HSLColor.fromAHSL(
      1,
      hue,
      dark ? 0.35 : 0.55,
      dark ? 0.24 : 0.9,
    ).toColor();
    final foreground = HSLColor.fromAHSL(
      1,
      hue,
      dark ? 0.7 : 0.6,
      dark ? 0.8 : 0.3,
    ).toColor();

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: Text(
          monogramForHost(host),
          style: TextStyle(
            fontFamily: AppTypography.display,
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
            fontVariations: const [FontVariation.weight(700)],
            color: foreground,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Stable hue in degrees for [host] (FNV-1a over its code units).
double hueForHost(String host) {
  var hash = 0x811c9dc5;
  for (final unit in host.toLowerCase().codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
  }
  return (hash % 360).toDouble();
}

/// First letter of the registrable-looking part of [host]: "m.example.com"
/// gives "E". Falls back to a globe-like dot for empty hosts.
String monogramForHost(String host) {
  final parts = host
      .toLowerCase()
      .split('.')
      .where((part) => part.isNotEmpty && part != 'www' && part != 'm')
      .toList();
  if (parts.isEmpty) return '•';
  final name = parts.length >= 2 ? parts[parts.length - 2] : parts.first;
  final letter = name.characters.firstWhere(
    (character) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(character),
    orElse: () => '•',
  );
  return letter.toUpperCase();
}
