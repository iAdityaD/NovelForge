import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/theme_setting.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/theme/tokens.dart';

/// More → Appearance: the app theme. Reader colours stay in the reader's
/// own settings.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  static const _options = {
    AppThemeSetting.system: (
      'Follow your device',
      'Light or dark with the system',
      Icons.brightness_auto_outlined,
    ),
    AppThemeSetting.light: (
      'Light',
      'Warm paper tones',
      Icons.light_mode_outlined,
    ),
    AppThemeSetting.dark: ('Dark', 'Cool ink tones', Icons.dark_mode_outlined),
    AppThemeSetting.amoled: (
      'AMOLED black',
      'Pure black, easiest on OLED screens at night',
      Icons.contrast_rounded,
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appThemeSettingProvider);
    final notifier = ref.read(appThemeSettingProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          const SectionHeader('Theme'),
          RadioGroup<AppThemeSetting>(
            groupValue: current,
            onChanged: (value) {
              if (value != null) notifier.select(value);
            },
            child: GroupedCard(
              children: [
                for (final MapEntry(key: setting, value: option)
                    in _options.entries)
                  RadioListTile<AppThemeSetting>(
                    value: setting,
                    secondary: Icon(option.$3),
                    title: Text(option.$1),
                    subtitle: Text(option.$2),
                  ),
              ],
            ),
          ),
          const SectionHeader('Text'),
          const GroupedCard(
            children: [
              ListTile(
                leading: Icon(Icons.format_size_rounded),
                title: Text('Text size'),
                subtitle: Text(
                  'Follows your device. The reader has its own zoom.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
