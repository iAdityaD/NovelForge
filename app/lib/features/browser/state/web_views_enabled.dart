import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'web_views_enabled.g.dart';

/// Widget tests run without a native WebView; they override this to false
/// and the browser shows a plain placeholder instead.
@Riverpod(keepAlive: true)
bool webViewsEnabled(Ref ref) => true;
