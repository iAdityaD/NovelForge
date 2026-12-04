import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'site_avatar.dart';

/// One site in a list (history, bookmarks): avatar, title, host and an
/// optional trailing detail such as the visit time.
class SiteRow extends StatelessWidget {
  const SiteRow({
    required this.host,
    required this.title,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String host;
  final String title;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trailing = this.trailing;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      leading: SiteAvatar(host: host),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(host, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing == null
          ? null
          : Text(
              trailing,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      onTap: onTap,
    );
  }
}

/// Background revealed while swiping a row away to delete it.
class DeleteSwipeBackground extends StatelessWidget {
  const DeleteSwipeBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.errorContainer,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: Spacing.xl),
          child: Icon(
            Icons.delete_outline_rounded,
            color: colors.onErrorContainer,
          ),
        ),
      ),
    );
  }
}
