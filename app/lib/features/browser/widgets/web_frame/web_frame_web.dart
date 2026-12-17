import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// A page in an `<iframe>`, for the web build (D32). Sites that forbid
/// being framed stay blank; the browser's web notice offers to open them
/// in a new browser tab. The frame is sandboxed: no pop-ups, no access to
/// NovelForge, and it never reads the page.
class WebFrame extends StatefulWidget {
  const WebFrame({required this.url, required this.onLoaded, super.key});

  final String url;
  final VoidCallback onLoaded;

  @override
  State<WebFrame> createState() => _WebFrameState();
}

class _WebFrameState extends State<WebFrame> {
  static var _nextId = 0;
  late final String _viewType = 'novelforge-frame-${_nextId++}';
  late final web.HTMLIFrameElement _frame;

  @override
  void initState() {
    super.initState();
    _frame = web.HTMLIFrameElement()
      ..src = widget.url
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..referrerPolicy = 'no-referrer'
      ..setAttribute('sandbox', 'allow-scripts allow-same-origin allow-forms');
    _frame.onLoad.listen((_) => widget.onLoaded());
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _frame,
    );
  }

  @override
  void didUpdateWidget(WebFrame old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _frame.src = widget.url;
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
