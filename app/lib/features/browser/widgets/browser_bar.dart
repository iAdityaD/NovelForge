import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../ui/theme/tokens.dart';
import '../state/browser_tab.dart';

/// Bottom browser bar: back, address field, tab count, page menu, with a
/// thin progress line on top while loading (UI_UX.md, Browser).
class BrowserBar extends StatelessWidget {
  const BrowserBar({
    required this.tab,
    required this.tabCount,
    required this.onBack,
    required this.onAddressTap,
    required this.onTabsTap,
    required this.onMenuTap,
    super.key,
  });

  final BrowserTab tab;
  final int tabCount;
  final VoidCallback onBack;
  final VoidCallback onAddressTap;
  final VoidCallback onTabsTap;
  final VoidCallback onMenuTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = tab.isStartPage
        ? 'Search or type a web address'
        : displayHost(tab.url);
    final isSecure = tab.url.startsWith('https://');
    final leadingIcon = tab.isStartPage
        ? Icons.search_rounded
        : tab.isPrivate
        ? Icons.visibility_off_outlined
        : isSecure
        ? Icons.lock_outline_rounded
        : Icons.public_rounded;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 3,
              child: AnimatedOpacity(
                opacity: tab.isLoading ? 1 : 0,
                duration: Motion.medium,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: tab.progress.clamp(0, 1)),
                  duration: Motion.medium,
                  curve: Motion.standard,
                  // Indeterminate only while loading, so an idle bar never
                  // animates (and never keeps frames ticking).
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: !tab.isLoading ? 0 : (value > 0 ? value : null),
                    minHeight: 3,
                    backgroundColor: Colors.transparent,
                    borderRadius: BorderRadius.zero,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xs,
                Spacing.xs,
                Spacing.xs,
                Spacing.xs + Spacing.xxs,
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: tab.canGoBack ? onBack : null,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Address: $label',
                      excludeSemantics: true,
                      child: Material(
                        color: colors.surfaceContainerHigh,
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onAddressTap,
                          child: SizedBox(
                            height: Sizes.addressBarHeight,
                            child: Row(
                              children: [
                                const SizedBox(width: Spacing.md + Spacing.xxs),
                                Icon(
                                  leadingIcon,
                                  size: 18,
                                  color: tab.isPrivate || tab.isStartPage
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: Spacing.sm),
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: Motion.short,
                                    layoutBuilder: (current, previous) => Stack(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      children: [...previous, ?current],
                                    ),
                                    child: Text(
                                      label,
                                      key: ValueKey(label),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tab.isStartPage
                                          ? theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                )
                                          : theme.textTheme.titleSmall,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: Spacing.md),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '$tabCount open tabs',
                    onPressed: onTabsTap,
                    icon: _TabCountIcon(
                      count: tabCount,
                      color: tab.isPrivate ? colors.primary : colors.onSurface,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Page options',
                    onPressed: onMenuTap,
                    icon: const Icon(Icons.more_vert_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabCountIcon extends StatelessWidget {
  const _TabCountIcon({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.8),
        borderRadius: BorderRadius.circular(Radii.sm - 1),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
          fontVariations: const [FontVariation.weight(800)],
        ),
      ),
    );
  }
}
