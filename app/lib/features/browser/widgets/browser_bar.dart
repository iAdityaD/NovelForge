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
    final colors = Theme.of(context).colorScheme;
    final background = tab.isPrivate
        ? colors.inverseSurface
        : colors.surfaceContainer;
    final foreground = tab.isPrivate
        ? colors.onInverseSurface
        : colors.onSurface;
    final label = tab.isStartPage
        ? 'Search or type a web address'
        : displayHost(tab.url);

    return Material(
      color: background,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 2,
              child: tab.isLoading
                  ? LinearProgressIndicator(
                      value: tab.progress > 0 ? tab.progress : null,
                      minHeight: 2,
                      backgroundColor: Colors.transparent,
                    )
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.xs,
                vertical: Spacing.xs,
              ),
              child: IconTheme(
                data: IconThemeData(color: foreground),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: tab.canGoBack ? onBack : null,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Address: $label',
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(Radii.sheet * 2),
                          onTap: onAddressTap,
                          child: Ink(
                            height: Sizes.minTouchTarget - Spacing.xs,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                            ),
                            decoration: BoxDecoration(
                              color: foreground.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(
                                Radii.sheet * 2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  tab.isPrivate
                                      ? Icons.visibility_off_outlined
                                      : Icons.search,
                                  size: 18,
                                ),
                                const SizedBox(width: Spacing.sm),
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: foreground),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '$tabCount open tabs',
                      onPressed: onTabsTap,
                      icon: _TabCountIcon(count: tabCount, color: foreground),
                    ),
                    IconButton(
                      tooltip: 'Page options',
                      onPressed: onMenuTap,
                      icon: const Icon(Icons.more_vert),
                    ),
                  ],
                ),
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
        border: Border.all(color: color, width: 1.6),
        borderRadius: BorderRadius.circular(Spacing.xs + 1),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}
