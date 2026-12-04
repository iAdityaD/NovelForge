import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';

/// What the user can do with a long-pressed link.
enum LinkAction { openInNewTab, openInPrivateTab, copy }

Future<LinkAction?> showLinkSheet(BuildContext context, String url) {
  return showModalBottomSheet<LinkAction>(
    context: context,
    useRootNavigator: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(displayHost(url)),
            subtitle: Text(url, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.tab_outlined),
            title: const Text('Open in new tab'),
            onTap: () => Navigator.pop(context, LinkAction.openInNewTab),
          ),
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined),
            title: const Text('Open in private tab'),
            onTap: () => Navigator.pop(context, LinkAction.openInPrivateTab),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Copy link'),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (context.mounted) Navigator.pop(context, LinkAction.copy);
            },
          ),
        ],
      ),
    ),
  );
}
