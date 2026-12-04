import 'package:material_ui/material_ui.dart';

/// NovelForge brand palette.
///
/// - **Ember**: the forge's glow. Primary actions, progress, the Reader chip.
/// - **Tide**: a cool counterweight for secondary accents and success.
/// - **Plum**: private browsing, so it never looks like a normal tab.
/// - **Ink**: warm-neutral greys for light surfaces, cool inks for dark.
abstract final class Palette {
  // Ember
  static const ember50 = Color(0xFFFFF1EC);
  static const ember100 = Color(0xFFFFDCCF);
  static const ember200 = Color(0xFFFFB89F);
  static const ember300 = Color(0xFFFF916B);
  static const ember400 = Color(0xFFFF7A50);
  static const ember500 = Color(0xFFF2542D);
  static const ember600 = Color(0xFFC9381A);
  static const ember700 = Color(0xFF9E2A12);
  static const ember800 = Color(0xFF7A2410);
  static const ember900 = Color(0xFF3D0E02);

  // Tide
  static const tide100 = Color(0xFFC9F2EC);
  static const tide300 = Color(0xFF5FD4C6);
  static const tide500 = Color(0xFF1FA89A);
  static const tide700 = Color(0xFF0F6F66);
  static const tide900 = Color(0xFF00201C);

  // Plum (private browsing)
  static const plum100 = Color(0xFFEDE4FF);
  static const plum300 = Color(0xFFB79BFF);
  static const plum500 = Color(0xFF8E5CF6);
  static const plum700 = Color(0xFF5B2FC9);
  static const plum900 = Color(0xFF1C0A47);
  static const plumNight = Color(0xFF120C22);
  static const plumNightHigh = Color(0xFF1D1533);

  // Light neutrals (warm)
  static const paper = Color(0xFFFBFAF9);
  static const paperLow = Color(0xFFF6F4F2);
  static const paperMid = Color(0xFFF0EDEA);
  static const paperHigh = Color(0xFFEAE6E2);
  static const paperHighest = Color(0xFFE3DED9);
  static const inkText = Color(0xFF1A1817);
  static const inkMuted = Color(0xFF5E5955);
  static const inkOutline = Color(0xFF8F8984);
  static const inkHairline = Color(0xFFDDD8D3);

  // Dark neutrals (cool ink)
  static const night = Color(0xFF111216);
  static const nightLowest = Color(0xFF0B0C0F);
  static const nightLow = Color(0xFF17181D);
  static const nightMid = Color(0xFF1C1D23);
  static const nightHigh = Color(0xFF24252C);
  static const nightHighest = Color(0xFF2D2F37);
  static const nightText = Color(0xFFECE9E6);
  static const nightMuted = Color(0xFFB5B0AB);
  static const nightOutline = Color(0xFF7F7A76);
  static const nightHairline = Color(0xFF34353C);

  /// Glow behind brand moments (start page, empty states).
  static const LinearGradient emberGlow = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [ember400, ember600],
  );

  static const LinearGradient plumGlow = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [plum300, plum700],
  );
}
