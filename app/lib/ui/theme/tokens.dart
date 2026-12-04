/// Design tokens shared by every screen (UI_UX.md, Visual design).
/// Use these instead of literal numbers in widgets.
abstract final class Spacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class Radii {
  static const double card = 12;
  static const double sheet = 16;
}

abstract final class Durations {
  static const Duration short = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
}

abstract final class Sizes {
  /// Minimum touch target (UI_UX.md, principle 6).
  static const double minTouchTarget = 48;
}
