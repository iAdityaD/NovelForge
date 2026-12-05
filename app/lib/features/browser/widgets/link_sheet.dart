import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../ui/components/sheet_header.dart';
import '../../../ui/components/tinted_icon.dart';
import '../../../ui/theme/tokens.dart';

/// What the user can do with a long-pressed link.
enum LinkAction { openInNewTab, openInPrivateTab, addShortcut, copy }

Future<LinkAction?> showLinkSheet(BuildContext context, String url) {
  return showModalBottomSheet<LinkAction>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Spacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              host: displayHost(url),
              title: displayHost(url),
              url: url,
            ),
            ListTile(
              leading: const TintedIcon(Icons.tab_outlined),
              title: const Text('Open in new tab'),
              subtitle: const Text('Opens in the background'),
              onTap: () => Navigator.pop(context, LinkAction.openInNewTab),
            ),
            ListTile(
              leading: const TintedIcon(
                Icons.visibility_off_outlined,
                tint: IconTint.tertiary,
              ),
              title: const Text('Open in private tab'),
              onTap: () => Navigator.pop(context, LinkAction.openInPrivateTab),
            ),
            ListTile(
              leading: const TintedIcon(
                Icons.push_pin_outlined,
                tint: IconTint.secondary,
              ),
              title: const Text('Add site to shortcuts'),
              subtitle: Text('Pin ${displayHost(url)} to your home'),
              onTap: () => Navigator.pop(context, LinkAction.addShortcut),
            ),
            ListTile(
              leading: const TintedIcon(
                Icons.link_rounded,
                tint: IconTint.neutral,
              ),
              title: const Text('Copy link'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (context.mounted) Navigator.pop(context, LinkAction.copy);
              },
            ),
          ],
        ),
      ),
    ),
  );
}
