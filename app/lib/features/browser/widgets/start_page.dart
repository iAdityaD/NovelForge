import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/tokens.dart';

/// What a new tab shows before any page loads.
class StartPage extends StatelessWidget {
  const StartPage({
    required this.isPrivate,
    required this.onSearchTap,
    super.key,
  });

  final bool isPrivate;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPrivate
                  ? Icons.visibility_off_outlined
                  : Icons.auto_stories_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: Spacing.lg),
            Text(
              isPrivate ? 'Private tab' : 'Where are you reading today?',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              isPrivate
                  ? 'Pages you open here are not saved to history and this tab is '
                        'not restored. Cookies are still shared with normal tabs.'
                  : 'Open any reading site. NovelForge will learn to find the '
                        'chapter for you.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Spacing.xl),
            FilledButton.tonalIcon(
              onPressed: onSearchTap,
              icon: const Icon(Icons.search),
              label: const Text('Search or type a web address'),
            ),
          ],
        ),
      ),
    );
  }
}
