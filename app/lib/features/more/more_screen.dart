import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/routes.dart';
import '../../core/settings/theme_setting.dart';
import '../../ui/components/brand_mark.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// More: every setting and tool, grouped by what it is about (UI_UX.md,
/// Settings). Each row opens its own screen; nothing is changed here.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  static const _themeLabels = {
    AppThemeSetting.system: 'Follows your device',
    AppThemeSetting.light: 'Light',
    AppThemeSetting.dark: 'Dark',
    AppThemeSetting.amoled: 'AMOLED black',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final themeSetting = ref.watch(appThemeSettingProvider);
    Widget row(
      IconData icon,
      String title,
      String subtitle,
      String route, {
      IconTint tint = IconTint.primary,
    }) => ListTile(
      leading: TintedIcon(icon, tint: tint),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.push(route),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: Spacing.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xl,
                Spacing.xl,
                Spacing.xl,
                Spacing.sm,
              ),
              child: Row(
                children: [
                  const BrandMark(size: 52),
                  const SizedBox(width: Spacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Wordmark(fontSize: 26),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          'Read comics and novels from any site',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader('Library and updates'),
            GroupedCard(
              children: [
                row(
                  Icons.notifications_active_outlined,
                  'Updates',
                  'How often to check, Wi-Fi, notifications',
                  AppRoutes.updateSettings,
                ),
              ],
            ),
            const SectionHeader('Browsing'),
            GroupedCard(
              children: [
                row(
                  Icons.public_rounded,
                  'Browser',
                  'Search engine, auto reader mode, clearing data',
                  AppRoutes.browserSettings,
                  tint: IconTint.secondary,
                ),
                row(
                  Icons.shield_outlined,
                  'Ad-blocker and redirects',
                  'Filter lists, sites it is off for, blocked redirects',
                  AppRoutes.adBlocker,
                  tint: IconTint.secondary,
                ),
                row(
                  Icons.bookmark_border_rounded,
                  'Bookmarks',
                  'Pages you saved',
                  AppRoutes.bookmarks,
                  tint: IconTint.secondary,
                ),
                row(
                  Icons.auto_fix_high_outlined,
                  'Site rules',
                  'Fixes you made with Fix this page',
                  AppRoutes.siteRules,
                  tint: IconTint.secondary,
                ),
              ],
            ),
            const SectionHeader('App'),
            GroupedCard(
              children: [
                row(
                  Icons.palette_outlined,
                  'Appearance',
                  _themeLabels[themeSetting]!,
                  AppRoutes.appearance,
                  tint: IconTint.tertiary,
                ),
                row(
                  Icons.code_rounded,
                  'Developer',
                  'Analysis overlay, recipes, saved pages',
                  AppRoutes.developer,
                  tint: IconTint.tertiary,
                ),
                row(
                  Icons.info_outline_rounded,
                  'About',
                  'Version, privacy, what works on the web',
                  AppRoutes.about,
                  tint: IconTint.tertiary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
