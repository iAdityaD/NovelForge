import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Clears the WebView's HTTP cache, cookies and web storage for every site.
/// Shortcuts, bookmarks, history and site icons are app data and stay.
Future<void> clearCacheAndSiteData() async {
  await InAppWebViewController.clearAllCache();
  await CookieManager.instance().deleteAllCookies();
  await WebStorageManager.instance().deleteAllData();
}
