import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/navigation/library_hooks.dart';
import '../core/navigation/site_rule_hooks.dart';
import '../core/settings/theme_setting.dart';
import '../features/library/library_hooks_impl.dart';
import '../features/site_rules/site_rule_hooks_impl.dart';
import '../ui/theme/app_theme.dart';
import 'router.dart';

/// Root widget: wires the router and the design-system themes.
class NovelForgeApp extends ConsumerWidget {
  const NovelForgeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeSetting = ref.watch(appThemeSettingProvider);
    final router = ref.watch(appRouterProvider);

    // The app layer wires features together: the library's shelves and
    // title sheet reach the browser through this hook.
    return ProviderScope(
      overrides: [
        libraryHooksProvider.overrideWithValue(libraryHooks),
        siteRuleHooksProvider.overrideWithValue(siteRuleHooks),
      ],
      child: MaterialApp.router(
        title: 'NovelForge',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: themeSetting == AppThemeSetting.amoled
            ? AppTheme.amoled()
            : AppTheme.dark(),
        themeMode: themeSetting.themeMode,
        routerConfig: router,
      ),
    );
  }
}
