import 'package:material_ui/material_ui.dart';

import '../../../ui/components/option_chips.dart';
import '../../../ui/theme/tokens.dart';
import '../state/reader_settings.dart';
import '../state/reading_mode.dart';

/// Reader settings (UI_UX.md, Reader settings): "This series" changes only
/// the series being read, "Default" every series without its own. Changes
/// apply as they are made.
Future<void> showReaderSettings(
  BuildContext context, {
  required String? seriesName,
  required ReaderSettings? series,
  required ReaderSettings defaults,
  required ValueChanged<ReaderSettings> onSeriesChanged,
  required VoidCallback onSeriesReset,
  required ValueChanged<ReaderSettings> onDefaultsChanged,
  required VoidCallback onOpenOriginal,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      maxChildSize: 0.95,
      builder: (context, scrollController) => _ReaderSettings(
        scrollController: scrollController,
        seriesName: seriesName,
        series: series,
        defaults: defaults,
        onSeriesChanged: onSeriesChanged,
        onSeriesReset: onSeriesReset,
        onDefaultsChanged: onDefaultsChanged,
        onOpenOriginal: onOpenOriginal,
      ),
    ),
  );
}

class _ReaderSettings extends StatefulWidget {
  const _ReaderSettings({
    required this.scrollController,
    required this.seriesName,
    required this.series,
    required this.defaults,
    required this.onSeriesChanged,
    required this.onSeriesReset,
    required this.onDefaultsChanged,
    required this.onOpenOriginal,
  });

  final ScrollController scrollController;
  final String? seriesName;
  final ReaderSettings? series;
  final ReaderSettings defaults;
  final ValueChanged<ReaderSettings> onSeriesChanged;
  final VoidCallback onSeriesReset;
  final ValueChanged<ReaderSettings> onDefaultsChanged;
  final VoidCallback onOpenOriginal;

  @override
  State<_ReaderSettings> createState() => _ReaderSettingsState();
}

class _ReaderSettingsState extends State<_ReaderSettings> {
  late ReaderSettings? _series = widget.series;
  late ReaderSettings _defaults = widget.defaults;
  late bool _seriesTab = widget.seriesName != null;

  void _changeSeries(ReaderSettings settings) {
    setState(() => _series = settings);
    widget.onSeriesChanged(settings);
  }

  void _changeDefaults(ReaderSettings settings) {
    setState(() => _defaults = settings);
    widget.onDefaultsChanged(settings);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final seriesName = widget.seriesName;
    final settings = _seriesTab ? (_series ?? _defaults) : _defaults;
    final onChanged = _seriesTab ? _changeSeries : _changeDefaults;

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.only(
        bottom: Spacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Spacing.md,
            runSpacing: Spacing.sm,
            children: [
              Text('Reader', style: theme.textTheme.titleLarge),
              if (seriesName != null)
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('This series')),
                    ButtonSegment(value: false, label: Text('Default')),
                  ],
                  selected: {_seriesTab},
                  onSelectionChanged: (selection) =>
                      setState(() => _seriesTab = selection.single),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            Spacing.sm,
            Spacing.lg,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _seriesTab
                      ? (_series == null
                            ? 'Using your defaults. A change here applies '
                                  'to $seriesName only.'
                            : 'Only for $seriesName.')
                      : 'For every series without its own settings.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (_seriesTab && _series != null)
                TextButton(
                  onPressed: () {
                    setState(() => _series = null);
                    widget.onSeriesReset();
                  },
                  child: const Text('Use defaults'),
                ),
            ],
          ),
        ),
        ReaderSettingsControls(settings: settings, onChanged: onChanged),
        const SizedBox(height: Spacing.sm),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          leading: const Icon(Icons.public_rounded),
          title: const Text('Open original page'),
          onTap: () {
            Navigator.pop(context);
            widget.onOpenOriginal();
          },
        ),
      ],
    );
  }
}

/// Every reader setting as chips, sliders and switches.
class ReaderSettingsControls extends StatelessWidget {
  const ReaderSettingsControls({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final ReaderSettings settings;
  final ValueChanged<ReaderSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OptionChips<PageStyle>(
          label: 'Style',
          options: PageStyle.values,
          labelOf: (style) => style.label,
          selected: s.style,
          onSelected: (style) => onChanged(
            s.copyWith(
              style: style,
              // Pages turn sideways unless the user picks otherwise.
              direction:
                  style != PageStyle.longStrip &&
                      s.direction == PageDirection.vertical &&
                      s.style == PageStyle.longStrip
                  ? PageDirection.leftToRight
                  : s.direction,
            ),
          ),
        ),
        OptionChips<PageDirection>(
          label: 'Direction',
          options: s.isPaged
              ? PageDirection.values
              : const [PageDirection.vertical],
          labelOf: (direction) => direction.label,
          selected: s.isPaged ? s.direction : PageDirection.vertical,
          onSelected: (direction) =>
              onChanged(s.copyWith(direction: direction)),
        ),
        if (!s.isPaged)
          OptionChips<int>(
            label: 'Gap between pages',
            options: ReaderSettings.gapOptions,
            labelOf: (gap) => gap == 0 ? 'None' : '${gap}px',
            selected: s.gap,
            onSelected: (gap) => onChanged(s.copyWith(gap: gap)),
          ),
        OptionChips<int>(
          label: 'Progress line',
          options: ReaderSettings.progressOptions,
          labelOf: (size) => size == 0 ? 'None' : '${size}px',
          selected: s.progressSize,
          onSelected: (size) => onChanged(s.copyWith(progressSize: size)),
        ),
        OptionChips<int>(
          label: 'Next chapter automatically',
          options: ReaderSettings.autoNextOptions,
          labelOf: (seconds) => seconds == 0 ? 'Off' : '$seconds s',
          selected: s.autoNextSeconds,
          onSelected: (seconds) =>
              onChanged(s.copyWith(autoNextSeconds: seconds)),
        ),
        OptionChips<HideControls>(
          label: 'Hide controls',
          options: HideControls.values,
          labelOf: (hide) => hide.label,
          selected: s.hideControls,
          onSelected: (hide) => onChanged(s.copyWith(hideControls: hide)),
        ),
        _SliderRow(
          label: 'Play speed',
          value: s.playSpeed,
          min: ReaderSettings.minPlaySpeed,
          max: ReaderSettings.maxPlaySpeed,
          divisions: 11,
          format: (value) => '${value.toStringAsFixed(2)}×',
          onChanged: (value) => onChanged(s.copyWith(playSpeed: value)),
        ),
        if (!s.isPaged)
          _SliderRow(
            label: 'Zoom',
            value: s.zoom,
            min: ReaderSettings.minZoom,
            max: ReaderSettings.maxZoom,
            divisions: 15,
            format: (value) => '${(value * 100).round()}%',
            onChanged: (value) => onChanged(s.copyWith(zoom: value)),
          ),
        OptionChips<TapZones>(
          label: 'Tap zones',
          options: TapZones.values,
          labelOf: (zones) => zones.label,
          selected: s.tapZones,
          onSelected: (zones) => onChanged(s.copyWith(tapZones: zones)),
        ),
        OptionChips<ReaderBackground>(
          label: 'Background',
          options: ReaderBackground.values,
          labelOf: (background) => background.label,
          selected: s.background,
          onSelected: (background) =>
              onChanged(s.copyWith(background: background)),
        ),
        OptionSection(
          label: 'Orientation',
          child: SegmentedButton<ReaderOrientation>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ReaderOrientation.portrait,
                icon: Icon(Icons.stay_current_portrait_rounded),
                label: Text('Portrait'),
              ),
              ButtonSegment(
                value: ReaderOrientation.landscape,
                icon: Icon(Icons.stay_current_landscape_rounded),
                label: Text('Landscape'),
              ),
            ],
            selected: {?s.orientation},
            onSelectionChanged: (selection) => onChanged(
              s.copyWith(
                orientation: selection.isEmpty ? null : selection.first,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            Spacing.xs,
            Spacing.xl,
            0,
          ),
          child: Text(
            s.orientation == null
                ? 'Follows your phone.'
                : 'Locked while reading.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          title: const Text('Auto-scroll when a chapter opens'),
          subtitle: const Text('Long strip only'),
          value: s.autoPlay,
          onChanged: (value) => onChanged(s.copyWith(autoPlay: value)),
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          title: const Text('Pinch to zoom'),
          value: s.pinchToZoom,
          onChanged: (value) => onChanged(s.copyWith(pinchToZoom: value)),
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          title: const Text('Double-tap to zoom'),
          value: s.doubleTapToZoom,
          onChanged: (value) => onChanged(s.copyWith(doubleTapToZoom: value)),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.format,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value) format;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return OptionSection(
      label: label,
      child: Row(
        children: [
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              label: format(value),
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              format(value),
              textAlign: TextAlign.end,
              style: theme.textTheme.labelLarge,
            ),
          ),
        ],
      ),
    );
  }
}
