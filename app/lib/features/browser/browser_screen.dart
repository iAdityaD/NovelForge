import 'package:material_ui/material_ui.dart';

import '../../ui/components/empty_state.dart';

/// Placeholder for the browser (M1 adds tabs, address bar and the WebView).
class BrowserScreen extends StatelessWidget {
  const BrowserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.public,
          title: 'Browser coming in M1',
          message:
              'Open any reading site and NovelForge will find the '
              'chapter for you.',
        ),
      ),
    );
  }
}
