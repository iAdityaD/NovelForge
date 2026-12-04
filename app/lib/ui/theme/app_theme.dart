import 'package:material_ui/material_ui.dart';

import 'palette.dart';
import 'tokens.dart';
import 'typography.dart';

/// Material 3 themes built from the NovelForge palette. Every component the
/// app uses is themed here so screens never need one-off styles.
abstract final class AppTheme {
  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Palette.ember600,
    onPrimary: Colors.white,
    primaryContainer: Palette.ember100,
    onPrimaryContainer: Palette.ember900,
    secondary: Palette.tide700,
    onSecondary: Colors.white,
    secondaryContainer: Palette.tide100,
    onSecondaryContainer: Palette.tide900,
    tertiary: Palette.plum700,
    onTertiary: Colors.white,
    tertiaryContainer: Palette.plum100,
    onTertiaryContainer: Palette.plum900,
    error: Color(0xFFBA1A1A),
    onError: Colors.white,
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410002),
    surface: Palette.paper,
    onSurface: Palette.inkText,
    onSurfaceVariant: Palette.inkMuted,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Palette.paperLow,
    surfaceContainer: Palette.paperMid,
    surfaceContainerHigh: Palette.paperHigh,
    surfaceContainerHighest: Palette.paperHighest,
    outline: Palette.inkOutline,
    outlineVariant: Palette.inkHairline,
    inverseSurface: Palette.nightMid,
    onInverseSurface: Palette.nightText,
    inversePrimary: Palette.ember300,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Palette.ember400,
    onPrimary: Palette.ember900,
    primaryContainer: Palette.ember800,
    onPrimaryContainer: Palette.ember100,
    secondary: Palette.tide300,
    onSecondary: Palette.tide900,
    secondaryContainer: Palette.tide700,
    onSecondaryContainer: Palette.tide100,
    tertiary: Palette.plum300,
    onTertiary: Palette.plum900,
    tertiaryContainer: Palette.plum700,
    onTertiaryContainer: Palette.plum100,
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Palette.night,
    onSurface: Palette.nightText,
    onSurfaceVariant: Palette.nightMuted,
    surfaceContainerLowest: Palette.nightLowest,
    surfaceContainerLow: Palette.nightLow,
    surfaceContainer: Palette.nightMid,
    surfaceContainerHigh: Palette.nightHigh,
    surfaceContainerHighest: Palette.nightHighest,
    outline: Palette.nightOutline,
    outlineVariant: Palette.nightHairline,
    inverseSurface: Palette.paperMid,
    onInverseSurface: Palette.inkText,
    inversePrimary: Palette.ember600,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  /// True black for OLED screens, kind to long reading sessions.
  static final ColorScheme amoledScheme = darkScheme.copyWith(
    surface: Colors.black,
    surfaceContainerLowest: Colors.black,
    surfaceContainerLow: const Color(0xFF0A0A0C),
    surfaceContainer: const Color(0xFF111114),
    surfaceContainerHigh: const Color(0xFF18181C),
    surfaceContainerHighest: const Color(0xFF202026),
    outlineVariant: const Color(0xFF26272C),
  );

  /// Private browsing: a plum night, never mistaken for a normal tab.
  static final ColorScheme privateScheme = darkScheme.copyWith(
    primary: Palette.plum300,
    onPrimary: Palette.plum900,
    primaryContainer: Palette.plum700,
    onPrimaryContainer: Palette.plum100,
    surface: Palette.plumNight,
    surfaceContainerLow: const Color(0xFF17102B),
    surfaceContainer: Palette.plumNightHigh,
    surfaceContainerHigh: const Color(0xFF241A3E),
    surfaceContainerHighest: const Color(0xFF2C2149),
    outlineVariant: const Color(0xFF342A52),
  );

  static ThemeData light() => _build(lightScheme);
  static ThemeData dark() => _build(darkScheme);
  static ThemeData amoled() => _build(amoledScheme);
  static ThemeData private() => _build(privateScheme);

  static ThemeData _build(ColorScheme colors) {
    final text = AppTypography.textTheme(
      colors.onSurface,
      colors.onSurfaceVariant,
    );
    const pill = StadiumBorder();
    final buttonText = text.labelLarge;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      textTheme: text,
      fontFamily: AppTypography.body,
      scaffoldBackgroundColor: colors.surface,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.primaryContainer,
        indicatorShape: pill,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected)
                ? colors.onSurface
                : colors.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: colors.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: Spacing.md,
        contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        iconColor: colors.onSurfaceVariant,
        titleTextStyle: text.titleMedium?.copyWith(fontSize: 15),
        subtitleTextStyle: text.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: pill,
          textStyle: buttonText,
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: pill, textStyle: buttonText),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 2,
        highlightElevation: 4,
        shape: const StadiumBorder(),
        extendedTextStyle: buttonText,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          textStyle: text.labelLarge,
          selectedBackgroundColor: colors.primaryContainer,
          selectedForegroundColor: colors.onPrimaryContainer,
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: colors.outlineVariant),
        backgroundColor: colors.surfaceContainerLow,
        labelStyle: text.labelLarge?.copyWith(color: colors.onSurface),
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.xs,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerHigh),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        textStyle: WidgetStatePropertyAll(text.bodyLarge),
        hintStyle: WidgetStatePropertyAll(
          text.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: Spacing.lg),
        ),
        constraints: const BoxConstraints(minHeight: 52),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: text.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: colors.onInverseSurface,
        ),
        actionTextColor: colors.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        insetPadding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          0,
          Spacing.lg,
          Spacing.lg,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.onPrimary
              : colors.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primary
              : colors.surfaceContainerHighest,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : colors.outline,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: Colors.transparent,
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
        labelColor: colors.onSurface,
        unselectedLabelColor: colors.onSurfaceVariant,
        indicatorColor: colors.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: colors.outlineVariant,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        textStyle: text.bodyLarge,
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.inverseSurface,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        textStyle: text.labelMedium?.copyWith(color: colors.onInverseSurface),
      ),
    );
  }
}
