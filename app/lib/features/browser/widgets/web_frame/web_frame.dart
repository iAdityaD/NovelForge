// The page view of the web build: a plain frame, since a web page cannot
// host the Android WebView (DECISIONS.md D32).
export 'web_frame_stub.dart' if (dart.library.js_interop) 'web_frame_web.dart';
