import 'package:material_ui/material_ui.dart';

import '../../../ui/components/section_header.dart';
import '../../../ui/theme/tokens.dart';
import '../state/reading_mode.dart';

/// Reader settings: mode (remembered per site) and background.
Future<void> showReaderSettings(
  BuildContext context, {
  required ReadingMode mode,
  required ReaderBackground background,
  required ValueChanged<ReadingMode> onModeChanged,
  required ValueChanged<ReaderBackground> onBackgroundChanged,
  required VoidCallback onOpenOriginal,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ReaderSettings(
      mode: mode,
      background: background,
      onModeChanged: onModeChanged,
      onBackgroundChanged: onBackgroundChanged,
      onOpenOriginal: onOpenOriginal,
    ),
  );
}

class _ReaderSettings extends StatefulWidget {
  const _ReaderSettings({
    required this.mode,
    required this.background,
    required this.onModeChanged,
    required this.onBackgroundChanged,
    required this.onOpenOriginal,
  });

  final ReadingMode mode;
  final ReaderBackground background;
  final ValueChanged<ReadingMode> onModeChanged;
  final ValueChanged<ReaderBackground> onBackgroundChanged;
  final VoidCallback onOpenOriginal;

  @override
  State<_ReaderSettings> createState() => _ReaderSettingsState();
}

class _ReaderSettingsState extends State<_ReaderSettings> {
  late ReadingMode _mode = widget.mode;
  late ReaderBackground _background = widget.background;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Text('Reader', style: theme.textTheme.titleLarge),
            ),
            const SectionHeader('Reading mode'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: SegmentedButton<ReadingMode>(
                showSelectedIcon: false,
                segments: [
                  for (final mode in ReadingMode.values)
                    ButtonSegment(value: mode, label: Text(mode.label)),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  setState(() => _mode = selection.single);
                  widget.onModeChanged(selection.single);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xl,
                Spacing.sm,
                Spacing.xl,
                0,
              ),
              child: Text(
                '${_mode.description} Remembered for this site.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SectionHeader('Background'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: SegmentedButton<ReaderBackground>(
                showSelectedIcon: false,
                segments: [
                  for (final background in ReaderBackground.values)
                    ButtonSegment(
                      value: background,
                      icon: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: background.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.outline,
                            width: 0.5,
                          ),
                        ),
                      ),
                      label: Text(background.label),
                    ),
                ],
                selected: {_background},
                onSelectionChanged: (selection) {
                  setState(() => _background = selection.single);
                  widget.onBackgroundChanged(selection.single);
                },
              ),
            ),
            const SizedBox(height: Spacing.md),
            ListTile(
              leading: const Icon(Icons.public_rounded),
              title: const Text('Open original page'),
              onTap: () {
                Navigator.pop(context);
                widget.onOpenOriginal();
              },
            ),
          ],
        ),
      ),
    );
  }
}
