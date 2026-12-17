import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../ui/theme/tokens.dart';

/// Shown over pages in the web build: what works here, and a way out when
/// a site refuses to be shown inside another page (D32).
class WebPageNotice extends StatelessWidget {
  const WebPageNotice({required this.url, required this.onClose, super.key});

  final String url;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Material(
          color: colors.inverseSurface,
          elevation: 3,
          borderRadius: BorderRadius.circular(Radii.card),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.xs,
              Spacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: colors.onInverseSurface,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    'Web preview. Blank page? The site does not allow being '
                    'shown here. The ad-blocker and reader mode work in the '
                    'Android app.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onInverseSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(
                    launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
                  ),
                  child: Text(
                    'Open',
                    style: TextStyle(color: colors.inversePrimary),
                  ),
                ),
                IconButton(
                  tooltip: 'Hide',
                  onPressed: onClose,
                  icon: Icon(
                    Icons.close_rounded,
                    color: colors.onInverseSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
