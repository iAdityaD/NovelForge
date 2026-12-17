import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/update_settings_repository.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// More → Updates: when and how library titles are checked for new
/// chapters. Titles can opt out on their own screen.
class UpdateSettingsScreen extends ConsumerWidget {
  const UpdateSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(updateSettingsProvider).value ?? defaultUpdateSettings;
    final store = ref.read(updateSettingsRepositoryProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Updates')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          if (kIsWeb)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.sm,
                Spacing.lg,
                0,
              ),
              child: Material(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(Radii.card),
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.lg),
                  child: Text(
                    'Automatic checks run in the Android app. On the web, '
                    'opening a series page checks it.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ),
          const SectionHeader('Automatic checks'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(Icons.update_rounded),
                title: const Text('Check automatically'),
                subtitle: const Text(
                  'Look at tracked series pages for new chapters',
                ),
                value: settings.automatic,
                onChanged: (value) =>
                    unawaited(store.setAutomatic(enabled: value)),
              ),
              ListTile(
                enabled: settings.automatic,
                leading: const TintedIcon(Icons.schedule_rounded),
                title: const Text('How often'),
                subtitle: Text('Every ${settings.intervalHours} hours'),
                onTap: () async {
                  final chosen = await showModalBottomSheet<int>(
                    context: context,
                    useRootNavigator: true,
                    showDragHandle: true,
                    builder: (context) => SafeArea(
                      child: RadioGroup<int>(
                        groupValue: settings.intervalHours,
                        onChanged: (value) => Navigator.pop(context, value),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final hours
                                in UpdateSettingsRepository.intervals)
                              RadioListTile<int>(
                                value: hours,
                                title: Text('Every $hours hours'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                  if (chosen != null) unawaited(store.setInterval(chosen));
                },
              ),
              SwitchListTile(
                secondary: const TintedIcon(Icons.wifi_rounded),
                title: const Text('Only on Wi-Fi'),
                subtitle: const Text('Save mobile data'),
                value: settings.wifiOnly,
                onChanged: settings.automatic
                    ? (value) => unawaited(store.setWifiOnly(enabled: value))
                    : null,
              ),
            ],
          ),
          const SectionHeader('What to check'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.task_alt_rounded,
                  tint: IconTint.secondary,
                ),
                title: const Text('Skip completed and dropped'),
                subtitle: const Text('Only check what you still read'),
                value: settings.skipFinished,
                onChanged: (value) =>
                    unawaited(store.setSkipFinished(enabled: value)),
              ),
            ],
          ),
          const SectionHeader('Notifications'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.notifications_outlined,
                  tint: IconTint.tertiary,
                ),
                title: const Text('New chapter notifications'),
                subtitle: const Text('One notification per check'),
                value: settings.notify,
                onChanged: (value) =>
                    unawaited(store.setNotify(enabled: value)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
