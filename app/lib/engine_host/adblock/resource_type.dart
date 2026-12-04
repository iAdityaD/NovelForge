/// What a request loads, in filter-list terms (`$script`, `$image`, …).
enum ResourceType {
  document,
  subdocument,
  script,
  stylesheet,
  image,
  font,
  media,
  object,
  xmlhttprequest,
  ping,
  websocket,
  popup,
  other;

  static ResourceType? fromOption(String name) => switch (name) {
    'document' => document,
    'subdocument' => subdocument,
    'script' => script,
    'stylesheet' => stylesheet,
    'image' => image,
    'font' => font,
    'media' => media,
    'object' || 'object-subrequest' => object,
    'xmlhttprequest' || 'xhr' => xmlhttprequest,
    'ping' || 'beacon' => ping,
    'websocket' => websocket,
    'popup' => popup,
    'other' => other,
    _ => null,
  };

  /// Short label for the blocked-requests list.
  String get label => switch (this) {
    document => 'Page',
    subdocument => 'Frame',
    script => 'Script',
    stylesheet => 'Style',
    image => 'Image',
    font => 'Font',
    media => 'Media',
    object => 'Plugin',
    xmlhttprequest => 'Data',
    ping => 'Ping',
    websocket => 'Socket',
    popup => 'Popup',
    other => 'Other',
  };
}

const _imageExtensions = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'avif',
  'svg',
  'ico',
  'bmp',
  'jxl',
};
const _fontExtensions = {'woff', 'woff2', 'ttf', 'otf', 'eot'};
const _mediaExtensions = {'mp4', 'webm', 'm3u8', 'mp3', 'ogg', 'm4a', 'ts'};

/// The types a WebView sub-request may be. Android does not say what a
/// request is for, so the type comes from the `Accept` header and the file
/// extension; when both are vague (`*/*`, no extension) it could be a
/// script, a data request or something else, and all of those are returned.
Set<ResourceType> requestTypes({
  required Uri url,
  String? accept,
  bool isMainFrame = false,
}) {
  if (isMainFrame) return const {ResourceType.document};
  final acceptValue = (accept ?? '').toLowerCase();
  if (acceptValue.startsWith('image/')) return const {ResourceType.image};
  if (acceptValue.startsWith('text/css')) {
    return const {ResourceType.stylesheet};
  }
  if (acceptValue.startsWith('text/html') ||
      acceptValue.startsWith('application/xhtml')) {
    return const {ResourceType.subdocument};
  }
  if (url.scheme == 'ws' || url.scheme == 'wss') {
    return const {ResourceType.websocket};
  }
  final path = url.path.toLowerCase();
  final dot = path.lastIndexOf('.');
  final extension = dot >= 0 && dot > path.lastIndexOf('/')
      ? path.substring(dot + 1)
      : '';
  if (extension == 'js' || extension == 'mjs') {
    return const {ResourceType.script};
  }
  if (extension == 'css') return const {ResourceType.stylesheet};
  if (_imageExtensions.contains(extension)) return const {ResourceType.image};
  if (_fontExtensions.contains(extension)) return const {ResourceType.font};
  if (_mediaExtensions.contains(extension)) return const {ResourceType.media};
  if (acceptValue.startsWith('application/json')) {
    return const {ResourceType.xmlhttprequest};
  }
  return const {
    ResourceType.script,
    ResourceType.xmlhttprequest,
    ResourceType.ping,
    ResourceType.other,
  };
}
