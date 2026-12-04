import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../ui/theme/tokens.dart';
import '../state/browser_tab.dart';

/// Whether the reader toggle in the address pill has something to open.
enum ReaderToggle {
  /// The engine found nothing to read on this page (yet).
  unavailable,

  /// Chapter pages or text were found; tapping opens reader mode.
  available,
}

/// Top browsing header on web pages: back, forward, the address pill with
/// the reader toggle, reload, page menu and home, with a thin progress line
/// underneath (UI_UX.md, Browser). Always reachable when a popup or a
/// redirect takes over the page.
class BrowserHeader extends StatelessWidget {
  const BrowserHeader({
    required this.tab,
    required this.reader,
    required this.onBack,
    required this.onForward,
    required this.onAddressTap,
    required this.onReaderTap,
    required this.onReload,
    required this.onMenuTap,
    required this.onHome,
    super.key,
  });

  final BrowserTab tab;
  final ReaderToggle reader;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onAddressTap;
  final VoidCallback onReaderTap;

  /// Reloads, or stops while loading.
  final VoidCallback onReload;
  final VoidCallback onMenuTap;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.xs,
              vertical: Spacing.xs,
            ),
            child: Row(
              children: [
                _HeaderButton(
                  tooltip: 'Back',
                  icon: Icons.arrow_back_rounded,
                  onPressed: tab.canGoBack ? onBack : null,
                ),
                // Forward only takes room when there is somewhere to go,
                // so the address stays readable on narrow phones.
                if (tab.canGoForward)
                  _HeaderButton(
                    tooltip: 'Forward',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: onForward,
                  ),
                const SizedBox(width: Spacing.xxs),
                Expanded(
                  child: _AddressPill(
                    tab: tab,
                    reader: reader,
                    onTap: onAddressTap,
                    onReaderTap: onReaderTap,
                  ),
                ),
                const SizedBox(width: Spacing.xxs),
                _HeaderButton(
                  tooltip: tab.isLoading ? 'Stop loading' : 'Reload',
                  icon: tab.isLoading
                      ? Icons.close_rounded
                      : Icons.refresh_rounded,
                  onPressed: onReload,
                ),
                _HeaderButton(
                  tooltip: 'Page options',
                  icon: Icons.more_vert_rounded,
                  onPressed: onMenuTap,
                ),
                _HeaderButton(
                  tooltip: 'Home',
                  icon: Icons.home_outlined,
                  onPressed: onHome,
                ),
              ],
            ),
          ),
          _ProgressLine(tab: tab),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // 40 wide keeps six controls and a readable pill on a 360dp phone; the
    // 48 height keeps the touch target.
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: 40,
        height: Sizes.minTouchTarget,
      ),
    );
  }
}

class _AddressPill extends StatelessWidget {
  const _AddressPill({
    required this.tab,
    required this.reader,
    required this.onTap,
    required this.onReaderTap,
  });

  final BrowserTab tab;
  final ReaderToggle reader;
  final VoidCallback onTap;
  final VoidCallback onReaderTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final host = displayHost(tab.url);
    final isSecure = tab.url.startsWith('https://');
    final leadingIcon = tab.isPrivate
        ? Icons.visibility_off_outlined
        : isSecure
        ? Icons.lock_outline_rounded
        : Icons.public_rounded;
    final available = reader == ReaderToggle.available;

    return Material(
      color: colors.surfaceContainerHigh,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: Sizes.addressBarHeight,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: 'Address: $host',
                excludeSemantics: true,
                child: InkWell(
                  onTap: onTap,
                  child: Row(
                    children: [
                      const SizedBox(width: Spacing.md),
                      Icon(
                        leadingIcon,
                        size: 16,
                        color: tab.isPrivate
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: Spacing.xs),
                      Expanded(
                        child: Text(
                          host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontVariations: const [FontVariation.weight(600)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // A 48 × 48 tap target (accessibility) around a small tinted
            // pill that shows whether the engine found something.
            IconButton(
              tooltip: available
                  ? 'Reader mode'
                  : 'Reader mode (nothing found yet)',
              onPressed: onReaderTap,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: Sizes.minTouchTarget,
                height: Sizes.minTouchTarget,
              ),
              icon: AnimatedContainer(
                duration: Motion.of(context, Motion.medium),
                curve: Motion.standard,
                width: 38,
                height: 34,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: available
                      ? colors.primaryContainer
                      : Colors.transparent,
                ),
                child: Icon(
                  available
                      ? Icons.chrome_reader_mode_rounded
                      : Icons.chrome_reader_mode_outlined,
                  size: 20,
                  color: available
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.tab});

  final BrowserTab tab;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2,
      child: AnimatedOpacity(
        opacity: tab.isLoading ? 1 : 0,
        duration: Motion.medium,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: tab.progress.clamp(0, 1)),
          duration: Motion.medium,
          curve: Motion.standard,
          // Indeterminate only while loading, so an idle line never
          // animates (and never keeps frames ticking).
          builder: (context, value, _) => LinearProgressIndicator(
            value: !tab.isLoading ? 0 : (value > 0 ? value : null),
            minHeight: 2,
            backgroundColor: Colors.transparent,
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
    );
  }
}
