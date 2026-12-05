import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/site_rule_repository.dart';
import '../../../engine_host/bridge/engine_message.dart';
import '../../../engine_host/bridge/protocol.dart';
import '../../../engine_host/engine_results.dart';
import '../../../engine_host/tab_engines.dart';
import '../../../ui/theme/tokens.dart';

/// "Fix this page" (UI_UX.md, Element picker): the bar under the page while
/// the engine's picker is on. Steps: 1 Pages → 2 Next → 3 Previous → Save.
/// Taps in the page pick elements instead of following links; Smaller and
/// Larger move the selection to a child or parent element.
class PickerBar extends ConsumerStatefulWidget {
  const PickerBar({
    required this.tabId,
    required this.pageUrl,
    required this.isPrivate,
    required this.onClose,
    super.key,
  });

  final String tabId;
  final String pageUrl;
  final bool isPrivate;
  final VoidCallback onClose;

  @override
  ConsumerState<PickerBar> createState() => _PickerBarState();
}

class _PickerBarState extends ConsumerState<PickerBar> {
  static const _steps = PickerStep.values;

  late final TabEngines _engines = ref.read(tabEnginesProvider);
  int _index = 0;
  final Map<PickerStep, PickerResult> _picks = {};
  bool _closed = false;

  PickerStep get _step => _steps[_index];

  @override
  void initState() {
    super.initState();
    unawaited(_send(EngineCommand.pickerStart, _step.wireName));
  }

  @override
  void dispose() {
    if (!_closed) unawaited(_send(EngineCommand.pickerStop));
    super.dispose();
  }

  Future<void> _send(EngineCommand command, [Object? argument]) =>
      _engines.sendCommand(widget.tabId, command, argument);

  void _goTo(int index) {
    setState(() => _index = index);
    unawaited(_send(EngineCommand.pickerStart, _step.wireName));
  }

  /// A pick that counts: for the pages step it has to hold images.
  PickerResult? _usable(PickerStep step) {
    final pick = _picks[step];
    if (pick == null || pick.selector == null) return null;
    if (step == PickerStep.content && pick.imageCount == 0) return null;
    return pick;
  }

  void _onResult(PickerResult result) {
    if (result.step != _step) return;
    setState(() => _picks[result.step] = result);
  }

  void _close() {
    _closed = true;
    unawaited(_send(EngineCommand.pickerStop));
    ref.read(engineResultsProvider.notifier).clearPicker(widget.tabId);
    widget.onClose();
  }

  Future<void> _save() async {
    final content = _usable(PickerStep.content);
    final next = _usable(PickerStep.next);
    final prev = _usable(PickerStep.prev);
    final rule = (
      content: content?.selector,
      next: next?.selector,
      prev: prev?.selector,
    );
    final analysis = ref.read(engineResultsProvider)[widget.tabId]?.analysis;
    final repository = ref.read(siteRuleRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final host = SiteRuleRepository.hostOf(widget.pageUrl);
    final previous = await repository.save(
      widget.pageUrl,
      rule,
      // Private tabs keep no log of where they were.
      verdict: widget.isPrivate
          ? null
          : (
              kind: analysis?.kind.wireName ?? 'none',
              confidence: analysis?.kindConfidence ?? 0,
              pageCount: analysis?.extraction?.pages.length ?? 0,
              next: analysis?.extraction?.next?.url,
            ),
      rulePageCount: content?.imageCount ?? 0,
    );
    final engines = _engines;
    final tabId = widget.tabId;
    _close();
    await engines.sendCommand(tabId, EngineCommand.setRule, {
      'content': ?rule.content,
      'next': ?rule.next,
      'prev': ?rule.prev,
    });
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          behavior: SnackBarBehavior.floating,
          content: Text('Rule saved for $host'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => unawaited(() async {
              if (previous != null) {
                await repository.restore(previous);
              } else {
                await repository.delete(host);
              }
              await engines.sendCommand(
                tabId,
                EngineCommand.setRule,
                SiteRuleRepository.wireRule(previous),
              );
            }()),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      engineResultsProvider.select((all) => all[widget.tabId]?.picker),
      (_, result) {
        if (result != null) _onResult(result);
      },
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pick = _picks[_step];
    final usable = _usable(_step);
    final last = _index == _steps.length - 1;
    final anyPick = _steps.any((step) => _usable(step) != null);

    return Material(
      elevation: 6,
      color: colors.surfaceContainerHigh,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(Radii.card),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.sm,
          Spacing.xs,
          Spacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Fix this page',
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Cancel',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _close,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: Spacing.md),
              child: _StepRow(
                index: _index,
                done: {for (final step in _steps) step: _usable(step) != null},
                onTap: _goTo,
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Padding(
              padding: const EdgeInsets.only(right: Spacing.md),
              child: Text(
                _instruction(_step),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: Spacing.xs),
            Padding(
              padding: const EdgeInsets.only(right: Spacing.md),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _status(_step, pick),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: usable != null ? colors.primary : colors.onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Padding(
              padding: const EdgeInsets.only(right: Spacing.sm),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Spacing.sm,
                runSpacing: Spacing.xs,
                children: [
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.xs,
                    children: [
                      OutlinedButton.icon(
                        onPressed: pick?.selector == null
                            ? null
                            : () => _send(EngineCommand.pickerShrink),
                        icon: const Icon(Icons.zoom_in_map_rounded),
                        label: const Text('Smaller'),
                      ),
                      OutlinedButton.icon(
                        onPressed: pick?.selector == null
                            ? null
                            : () => _send(EngineCommand.pickerGrow),
                        icon: const Icon(Icons.zoom_out_map_rounded),
                        label: const Text('Larger'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: Spacing.xs,
                    runSpacing: Spacing.xs,
                    children: [
                      if (_index > 0)
                        TextButton(
                          onPressed: () => _goTo(_index - 1),
                          child: const Text('Back'),
                        ),
                      if (last)
                        FilledButton(
                          onPressed: anyPick ? _save : null,
                          child: const Text('Save'),
                        )
                      else
                        FilledButton.tonal(
                          onPressed: () => _goTo(_index + 1),
                          child: Text(usable != null ? 'Next' : 'Skip'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _instruction(PickerStep step) => switch (step) {
    PickerStep.content =>
      'Tap a page of the chapter, then tap Larger until every page is '
          'inside the box.',
    PickerStep.next =>
      'Tap the button that goes to the next chapter. Skip if there is none.',
    PickerStep.prev =>
      'Tap the button that goes to the previous chapter. Skip if there is '
          'none.',
  };

  static String _status(PickerStep step, PickerResult? pick) {
    if (pick == null || pick.selector == null) return 'Nothing selected yet';
    if (step == PickerStep.content) {
      final count = pick.imageCount;
      return count == 0
          ? 'No images in this box yet. Tap Larger.'
          : '$count ${count == 1 ? 'image' : 'images'} selected';
    }
    final label = pick.label.trim();
    return label.isEmpty ? 'Button selected' : 'Selected: “$label”';
  }
}

/// 1 Pages · 2 Next · 3 Previous; done steps show a check.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.done,
    required this.onTap,
  });

  final int index;
  final Map<PickerStep, bool> done;
  final ValueChanged<int> onTap;

  static const _labels = {
    PickerStep.content: 'Pages',
    PickerStep.next: 'Next',
    PickerStep.prev: 'Previous',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        for (final (position, step) in PickerStep.values.indexed) ...[
          if (position > 0)
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
          Flexible(
            child: Semantics(
              selected: position == index,
              button: true,
              label:
                  'Step ${position + 1}, ${_labels[step]}'
                  '${done[step]! ? ', done' : ''}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.pill),
                onTap: () => onTap(position),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 36),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.sm,
                      vertical: Spacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 10,
                          backgroundColor: position == index
                              ? colors.primary
                              : colors.surfaceContainerHighest,
                          foregroundColor: position == index
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                          child: done[step]!
                              ? const Icon(Icons.check_rounded, size: 14)
                              : Text(
                                  '${position + 1}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: position == index
                                        ? colors.onPrimary
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                        ),
                        const SizedBox(width: Spacing.xs),
                        Flexible(
                          child: Text(
                            _labels[step]!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: position == index
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
