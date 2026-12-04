import 'package:material_ui/material_ui.dart';

import '../../ui/components/empty_state.dart';

/// Placeholder for History (Reading and Browsing tabs arrive with M1/M4).
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: const EmptyState(
        icon: Icons.history,
        title: 'Nothing here yet',
        message: 'Pages and chapters you open will show up here.',
      ),
    );
  }
}
