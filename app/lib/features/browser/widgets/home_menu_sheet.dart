import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/routes.dart';
import '../../../core/settings/theme_setting.dart';
import '../../../ui/components/brand_mark.dart';
import '../../../ui/components/grouped_card.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/theme/tokens.dart';
import '../state/home_tools.dart';

/// What the home menu asks the browser to do.
enum HomeMenuAction { newPrivateTab, editShortcuts }

/// The app menu: tool tiles on top, then grouped settings rows. Opened from
/// the menu button on the home page.
Future<HomeMenuAction?> showHomeMenu(BuildContext context) {
  return showModalBottomSheet<HomeMenuAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _HomeMenu(),
  );
}

class _HomeMenu extends ConsumerWidget {
  const _HomeMenu();

  static const _themeLabels = {
    AppThemeSetting.system: 'System',
    AppThemeSetting.light: 'Light',
    AppThemeSetting.dark: 'Dark',
    AppThemeSetting.amoled: 'AMOLED black',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final themeSetting = ref.watch(appThemeSettingProvider);

    final router = GoRouter.of(context);
    void open(String route) {
      Navigator.pop(context);
      // History is a destination of the app shell: switch to it.
      if (route == AppRoutes.history) {
        router.go(route);
      } else {
        unawaited(router.push(route));
      }
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 104,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                children: [
                  for (final tool in HomeTool.values)
                    _ToolTile(
                      icon: tool.icon,
                      label: tool.label,
                      onTap: () => open(tool.route),
                    ),
                  _ToolTile(
                    icon: Icons.visibility_off_outlined,
                    label: 'Private tab',
                    onTap: () =>
                        Navigator.pop(context, HomeMenuAction.newPrivateTab),
                  ),
                  _ToolTile(
                    icon: Icons.dashboard_customize_outlined,
                    label: 'Shortcuts',
                    onTap: () =>
                        Navigator.pop(context, HomeMenuAction.editShortcuts),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.md),
            GroupedCard(
              children: [
                ListTile(
                  leading: const TintedIcon(Icons.contrast_rounded),
                  title: const Text('Theme'),
                  trailing: PopupMenuButton<AppThemeSetting>(
                    tooltip: 'Choose theme',
                    initialValue: themeSetting,
                    onSelected: (setting) => ref
                        .read(appThemeSettingProvider.notifier)
                        .select(setting),
                    itemBuilder: (context) => [
                      for (final MapEntry(key: setting, value: label)
                          in _themeLabels.entries)
                        PopupMenuItem(value: setting, child: Text(label)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _themeLabels[themeSetting]!,
                            style: theme.textTheme.labelLarge,
                          ),
                          const Icon(Icons.arrow_drop_down_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const TintedIcon(
                    Icons.public_rounded,
                    tint: IconTint.secondary,
                  ),
                  title: const Text('Browser'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => open(AppRoutes.browserSettings),
                ),
                ListTile(
                  leading: const TintedIcon(
                    Icons.rule_rounded,
                    tint: IconTint.secondary,
                  ),
                  title: const Text('Site rules'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => open(AppRoutes.siteRules),
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            GroupedCard(
              children: [
                ListTile(
                  leading: const BrandMark(size: 40),
                  title: const Text('About NovelForge'),
                  subtitle: const Text(
                    'Private by design: no accounts, no tracking',
                  ),
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'NovelForge',
                    applicationIcon: const BrandMark(size: 48),
                    applicationLegalese: 'Your history, shortcuts and settings stay on this device.',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 84,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.card),
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(Radii.card + 2),
              ),
              child: Icon(icon, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}
