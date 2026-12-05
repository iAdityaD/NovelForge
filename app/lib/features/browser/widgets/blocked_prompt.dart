import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/tokens.dart';

/// What the user chose for a blocked new window or redirect.
enum BlockChoice { alwaysBlock, blockOnce, allowOnce }

/// How long the prompt stays before it goes away on its own.
const Duration blockedPromptDuration = Duration(seconds: 8);

/// Shows the blocked window / redirect prompt at the bottom of the screen.
/// It never sticks: it closes on its own after [blockedPromptDuration]
/// (completing with null, which means "block this time").
Future<BlockChoice?> showBlockedPrompt(
  BuildContext context, {
  required String message,
}) {
  final done = Completer<BlockChoice?>();
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  final controller = messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      persist: false,
      duration: blockedPromptDuration,
      content: BlockedPrompt(
        message: message,
        onChoose: (choice) {
          if (!done.isCompleted) done.complete(choice);
          messenger.hideCurrentSnackBar();
        },
      ),
    ),
  );
  unawaited(
    controller.closed.then((_) {
      if (!done.isCompleted) done.complete(null);
    }),
  );
  return done.future;
}

/// The prompt's content: what happened and the three choices.
class BlockedPrompt extends StatelessWidget {
  const BlockedPrompt({
    super.key,
    required this.message,
    required this.onChoose,
  });

  final String message;
  final void Function(BlockChoice choice) onChoose;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.inversePrimary;
    Widget choice(String label, BlockChoice value) => TextButton(
      style: TextButton.styleFrom(foregroundColor: color),
      onPressed: () => onChoose(value),
      child: Text(label),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        const SizedBox(height: Spacing.xs),
        Wrap(
          spacing: Spacing.xs,
          children: [
            choice('Always block', BlockChoice.alwaysBlock),
            choice('Block this time', BlockChoice.blockOnce),
            choice('Allow this time', BlockChoice.allowOnce),
          ],
        ),
      ],
    );
  }
}
