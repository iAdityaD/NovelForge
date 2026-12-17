import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'open_url_request.g.dart';

/// A request from any screen to open [url] in the browser.
class OpenUrlRequest {
  const OpenUrlRequest(
    this.url, {
    this.inNewTab = false,
    this.isPrivate = false,
    this.openReader = false,
  });

  final String url;
  final bool inNewTab;
  final bool isPrivate;

  /// Open the reader as soon as the engine finds the chapter's pages.
  final bool openReader;
}

/// Mailbox for [OpenUrlRequest]s. Library, Updates, History and Bookmarks
/// post here and switch to the Browse tab; the browser consumes the request.
@Riverpod(keepAlive: true)
class OpenUrlRequests extends _$OpenUrlRequests {
  @override
  OpenUrlRequest? build() => null;

  void post(OpenUrlRequest request) => state = request;

  /// Returns the pending request, if any, and clears it.
  OpenUrlRequest? take() {
    final request = state;
    state = null;
    return request;
  }
}
