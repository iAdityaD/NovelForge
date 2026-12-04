import 'package:material_ui/material_ui.dart';

/// Design tokens shared by every screen (UI_UX.md, Visual design).
/// Use these instead of literal numbers in widgets.
abstract final class Spacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class Radii {
  static const double sm = 8;
  static const double card = 16;
  static const double sheet = 28;
  static const double pill = 999;
}

abstract final class Motion {
  static const Duration short = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration long = Duration(milliseconds: 400);
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeOutQuint;

  /// [duration], or zero when the user turned animations off in system
  /// settings (UI_UX.md, Motion).
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

abstract final class Sizes {
  /// Minimum touch target (UI_UX.md, principle 6).
  static const double minTouchTarget = 48;
  static const double addressBarHeight = 48;
  static const double avatar = 40;
}
