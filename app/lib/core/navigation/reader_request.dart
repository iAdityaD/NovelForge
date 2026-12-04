/// What the reader needs to know about the tab it reads from. The reader
/// follows the tab's engine results, and asks the browser to load the next
/// or previous chapter in that tab (ARCHITECTURE.md, module rules).
class ReaderRequest {
  const ReaderRequest({
    required this.tabId,
    required this.isPrivate,
    this.userAgent,
  });

  final String tabId;

  /// Private tabs leave no reading progress behind.
  final bool isPrivate;

  /// The tab's user agent when it differs from the WebView default
  /// (desktop mode), so image requests look like the page's own.
  final String? userAgent;
}
