import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/settings/theme_setting.dart';
import '../ui/theme/app_theme.dart';
import 'router.dart';

/// Root widget: wires the router and the design-system themes.
class NovelForgeApp extends ConsumerWidget {
  const NovelForgeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeSetting = ref.watch(appThemeSettingProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'NovelForge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: themeSetting == AppThemeSetting.amoled
          ? AppTheme.amoled()
          : AppTheme.dark(),
      themeMode: themeSetting.themeMode,
      routerConfig: router,
    );
  }
}
