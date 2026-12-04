import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/routes.dart';

/// The More hub: a grouped list that leads to focused sub-screens.
/// Entries are listed now and enabled as their milestones land.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.bookmark_outline),
            title: const Text('Bookmarks'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(AppRoutes.bookmarks),
          ),
          const _HubTile(icon: Icons.rule, title: 'Site rules'),
          const _HubTile(icon: Icons.settings_outlined, title: 'Settings'),
          const _HubTile(icon: Icons.code, title: 'Developer'),
          const _HubTile(icon: Icons.info_outline, title: 'About'),
        ],
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: const Text('Coming soon'),
      enabled: false,
    );
  }
}
