import 'package:material_ui/material_ui.dart';

import '../theme/palette.dart';
import '../theme/typography.dart';

/// The NovelForge mark: an open book whose pages rise into a spark, on an
/// ember tile. Drawn in code so it stays crisp at every size and needs no
/// image asset.
class BrandMark extends StatelessWidget {
  const BrandMark({this.size = 64, this.isPrivate = false, super.key});

  final double size;

  /// Private tabs use the plum tile.
  final bool isPrivate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'NovelForge',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _BrandMarkPainter(
            gradient: isPrivate ? Palette.plumGlow : Palette.emberGlow,
            glow: isPrivate ? Palette.plum500 : Palette.ember500,
          ),
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.gradient, required this.glow});

  final LinearGradient gradient;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final tile = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(s * 0.3),
    );

    // Soft glow under the tile.
    canvas.drawRRect(
      tile.shift(Offset(0, s * 0.06)),
      Paint()
        ..color = glow.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.08),
    );
    canvas.drawRRect(
      tile,
      Paint()..shader = gradient.createShader(Offset.zero & size),
    );

    final white = Paint()..color = Colors.white;
    final shade = Paint()..color = Colors.white.withValues(alpha: 0.72);

    // Open book: two pages meeting at the spine.
    final spineTop = Offset(s * 0.5, s * 0.46);
    final spineBottom = Offset(s * 0.5, s * 0.78);
    final left = Path()
      ..moveTo(spineTop.dx, spineTop.dy)
      ..quadraticBezierTo(s * 0.36, s * 0.38, s * 0.2, s * 0.42)
      ..lineTo(s * 0.2, s * 0.72)
      ..quadraticBezierTo(s * 0.36, s * 0.68, spineBottom.dx, spineBottom.dy)
      ..close();
    final right = Path()
      ..moveTo(spineTop.dx, spineTop.dy)
      ..quadraticBezierTo(s * 0.64, s * 0.38, s * 0.8, s * 0.42)
      ..lineTo(s * 0.8, s * 0.72)
      ..quadraticBezierTo(s * 0.64, s * 0.68, spineBottom.dx, spineBottom.dy)
      ..close();
    canvas
      ..drawPath(left, shade)
      ..drawPath(right, white);

    // Spark rising from the spine: a four-point star.
    final center = Offset(s * 0.5, s * 0.26);
    final r = s * 0.13;
    final spark = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r * 0.8, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r * 0.8, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(spark, white);
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) =>
      oldDelegate.gradient != gradient || oldDelegate.glow != glow;
}

/// "NovelForge" set in Sora, with "Forge" in the accent colour.
class Wordmark extends StatelessWidget {
  const Wordmark({this.fontSize = 28, super.key});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontFamily: AppTypography.display,
      fontSize: fontSize,
      height: 1.1,
      letterSpacing: -0.6,
      fontWeight: FontWeight.w700,
      fontVariations: const [FontVariation.weight(700)],
      color: colors.onSurface,
    );
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'Novel'),
          TextSpan(
            text: 'Forge',
            style: TextStyle(color: colors.primary),
          ),
        ],
      ),
      style: style,
      semanticsLabel: 'NovelForge',
    );
  }
}
