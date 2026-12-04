import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/components/brand_mark.dart';
import '../../../ui/components/site_avatar.dart';
import '../../../ui/theme/tokens.dart';
import '../state/recent_sites.dart';

/// What a new tab shows before any page loads: the brand, a large search
/// pill, and (in normal tabs) the sites the reader was on most recently.
class StartPage extends ConsumerWidget {
  const StartPage({
    required this.isPrivate,
    required this.onSearchTap,
    this.onSiteTap,
    super.key,
  });

  final bool isPrivate;
  final VoidCallback onSearchTap;
  final ValueChanged<String>? onSiteTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sites = isPrivate
        ? const <RecentSite>[]
        : ref.watch(recentSitesProvider).value ?? const <RecentSite>[];

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.75),
          radius: 1.1,
          colors: [
            colors.primaryContainer.withValues(
              alpha: theme.brightness == Brightness.dark ? 0.35 : 0.55,
            ),
            colors.surface.withValues(alpha: 0),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.xl,
            vertical: Spacing.xxl,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight - Spacing.xxl * 2,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: _Entrance(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandMark(size: 76, isPrivate: isPrivate),
                      const SizedBox(height: Spacing.lg),
                      if (isPrivate)
                        Text(
                          'Private tab',
                          style: theme.textTheme.headlineSmall,
                        )
                      else
                        const Wordmark(),
                      const SizedBox(height: Spacing.sm),
                      Text(
                        isPrivate
                            ? 'Pages you open here are not saved to history '
                                  'and this tab is not restored. Cookies are '
                                  'still shared with normal tabs.'
                            : 'Open any reading site. NovelForge finds the '
                                  'chapter and lines up its pages for you.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Spacing.xl),
                      _SearchPill(onTap: onSearchTap),
                      if (sites.isNotEmpty) ...[
                        const SizedBox(height: Spacing.xxl),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            'Jump back in',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: Spacing.md),
                        _RecentGrid(sites: sites, onTap: onSiteTap),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      label: 'Search or type a web address',
      excludeSemantics: true,
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: StadiumBorder(side: BorderSide(color: colors.outlineVariant)),
        elevation: 0,
        shadowColor: colors.primary.withValues(alpha: 0.25),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                const SizedBox(width: Spacing.lg + Spacing.xs),
                Icon(Icons.search_rounded, color: colors.primary),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    'Search or type a web address',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentGrid extends StatelessWidget {
  const _RecentGrid({required this.sites, required this.onTap});

  final List<RecentSite> sites;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: Spacing.sm,
      runSpacing: Spacing.md,
      alignment: WrapAlignment.start,
      children: [
        for (final site in sites)
          SizedBox(
            width: 76,
            child: Semantics(
              button: true,
              label: 'Open ${site.host}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.card),
                onTap: onTap == null ? null : () => onTap!(site.url),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                  child: Column(
                    children: [
                      SiteAvatar(host: site.host, size: 52),
                      const SizedBox(height: Spacing.sm),
                      Text(
                        site.host,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fades and lifts its child in once, when the start page first appears.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.long),
      curve: Motion.emphasized,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 16),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
