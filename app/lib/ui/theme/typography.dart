import 'package:material_ui/material_ui.dart';

/// Sora for display and titles (geometric, a little forged), Manrope for
/// everything you read (calm, very legible at small sizes). Both are
/// variable fonts; weights are set through the `wght` axis.
abstract final class AppTypography {
  static const display = 'Sora';
  static const body = 'Manrope';

  static TextStyle _style(
    String family,
    double size,
    double weight, {
    double height = 1.3,
    double letterSpacing = 0,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height,
    letterSpacing: letterSpacing,
    fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
    fontVariations: [FontVariation.weight(weight)],
  );

  static TextTheme textTheme(Color text, Color muted) {
    final theme = TextTheme(
      displayLarge: _style(display, 48, 700, height: 1.08, letterSpacing: -1.2),
      displayMedium: _style(display, 40, 700, height: 1.1, letterSpacing: -1),
      displaySmall: _style(display, 32, 650, height: 1.12, letterSpacing: -0.6),
      headlineLarge: _style(
        display,
        28,
        650,
        height: 1.18,
        letterSpacing: -0.4,
      ),
      headlineMedium: _style(
        display,
        24,
        650,
        height: 1.2,
        letterSpacing: -0.3,
      ),
      headlineSmall: _style(
        display,
        21,
        600,
        height: 1.25,
        letterSpacing: -0.2,
      ),
      titleLarge: _style(display, 19, 600, height: 1.28, letterSpacing: -0.1),
      titleMedium: _style(body, 16, 700, height: 1.35),
      titleSmall: _style(body, 14, 700, height: 1.35),
      bodyLarge: _style(body, 16, 500, height: 1.5),
      bodyMedium: _style(body, 14, 500, height: 1.45),
      bodySmall: _style(body, 12.5, 500, height: 1.4),
      labelLarge: _style(body, 14, 700, height: 1.2, letterSpacing: 0.1),
      labelMedium: _style(body, 12.5, 700, height: 1.2, letterSpacing: 0.2),
      labelSmall: _style(body, 11.5, 700, height: 1.2, letterSpacing: 0.3),
    );
    return theme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(bodySmall: theme.bodySmall?.copyWith(color: muted));
  }
}
