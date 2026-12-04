import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// A labelled row of choice chips: one option is selected (or none, when
/// [selected] is null). [extra] chips (such as "Select ▾") follow the
/// options. Used by settings-style sheets (UI_UX.md, Sheets).
class OptionChips<T> extends StatelessWidget {
  const OptionChips({
    required this.label,
    required this.options,
    required this.labelOf,
    required this.selected,
    required this.onSelected,
    this.extra = const [],
    super.key,
  });

  final String label;
  final List<T> options;
  final String Function(T option) labelOf;
  final T? selected;
  final ValueChanged<T> onSelected;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    return OptionSection(
      label: label,
      child: Wrap(
        spacing: Spacing.sm,
        runSpacing: Spacing.sm,
        children: [
          for (final option in options)
            ChoiceChip(
              label: Text(labelOf(option)),
              selected: option == selected,
              showCheckmark: false,
              onSelected: (_) => onSelected(option),
            ),
          ...extra,
        ],
      ),
    );
  }
}

/// A chip that opens a picker: shows the picked value (selected look) or
/// [label], with a drop-down arrow.
class PickerChip extends StatelessWidget {
  const PickerChip({
    required this.label,
    required this.onPressed,
    this.value,
    super.key,
  });

  final String label;
  final String? value;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              value ?? label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: Spacing.xxs),
          const Icon(Icons.arrow_drop_down_rounded, size: 18),
        ],
      ),
      selected: value != null,
      showCheckmark: false,
      onSelected: (_) => onPressed(),
    );
  }
}

/// A label above some controls, with the sheet's side padding.
class OptionSection extends StatelessWidget {
  const OptionSection({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.md,
        Spacing.xl,
        Spacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(label, style: theme.textTheme.titleSmall),
          ),
          const SizedBox(height: Spacing.sm),
          child,
        ],
      ),
    );
  }
}
