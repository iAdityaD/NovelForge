import 'package:material_ui/material_ui.dart';

/// Only the web build shows pages in a frame; the app uses its WebView.
class WebFrame extends StatelessWidget {
  const WebFrame({required this.url, required this.onLoaded, super.key});

  final String url;
  final VoidCallback onLoaded;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
