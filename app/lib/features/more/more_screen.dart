import 'package:material_ui/material_ui.dart';

/// The More hub: a grouped list that leads to focused sub-screens.
/// Entries are listed now and enabled as their milestones land.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: const [
          _HubTile(icon: Icons.bookmark_outline, title: 'Bookmarks'),
          _HubTile(icon: Icons.rule, title: 'Site rules'),
          _HubTile(icon: Icons.settings_outlined, title: 'Settings'),
          _HubTile(icon: Icons.code, title: 'Developer'),
          _HubTile(icon: Icons.info_outline, title: 'About'),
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
