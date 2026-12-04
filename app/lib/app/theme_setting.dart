import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'theme_setting.g.dart';

/// The user's theme choice. AMOLED is a dark theme with a pure black surface.
enum AppThemeSetting {
  system(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark),
  amoled(ThemeMode.dark);

  const AppThemeSetting(this.themeMode);

  final ThemeMode themeMode;
}

/// Current theme setting. Kept in memory for M0; persisted once the
/// settings repository exists.
@riverpod
class AppThemeSettingNotifier extends _$AppThemeSettingNotifier {
  @override
  AppThemeSetting build() => AppThemeSetting.system;

  void select(AppThemeSetting setting) => state = setting;
}
