import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../engine_host/dev_tools/dev_overlay_setting.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// Developer tools for checking what the engine sees on a page.
class DeveloperScreen extends ConsumerWidget {
  const DeveloperScreen({super.key});

  static const _legend = [
    (Color(0xFF1FA89A), 'Page', 'Kept as a chapter page, with its number'),
    (Color(0xFFF2A30F), 'Uncertain', 'Kept, but it does not match the others'),
    (Color(0xFFE5484D), 'Dropped', 'Left out, with the reason'),
    (Color(0xFF8E5CF6), 'Pending', 'Still waiting for its real image'),
    (Color(0xFF8F8984), 'Outside', 'Not in the chapter area'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overlay = ref.watch(devOverlayEnabledProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Developer')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          const SectionHeader('Engine'),
          GroupedCard(
            children: [
              SwitchListTile(
                secondary: const TintedIcon(
                  Icons.layers_outlined,
                  tint: IconTint.tertiary,
                ),
                title: const Text('Analysis overlay'),
                subtitle: const Text(
                  'Outline every image on pages with what the engine decided',
                ),
                value: overlay,
                onChanged: (enabled) => ref
                    .read(devOverlayEnabledProvider.notifier)
                    .set(enabled: enabled),
              ),
              const ListTile(
                leading: TintedIcon(
                  Icons.save_alt_rounded,
                  tint: IconTint.neutral,
                ),
                title: Text('Save page for testing'),
                subtitle: Text(
                  'While the overlay is on, the page menu can share a copy '
                  'of the page as a file. Scroll to the end of a chapter '
                  'first so every image has loaded.',
                ),
              ),
            ],
          ),
          const SectionHeader('Overlay colours'),
          GroupedCard(
            children: [
              for (final (color, title, description) in _legend)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.sm + 4),
                      border: Border.all(color: color, width: 3),
                    ),
                  ),
                  title: Text(title),
                  subtitle: Text(description),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(Spacing.xl),
            child: Text(
              'The overlay is drawn inside the page and never sends anything '
              'anywhere. Turn it off to browse normally.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
