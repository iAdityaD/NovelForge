/// Dart mirror of `engine/src/protocol.ts`.
///
/// The TypeScript file is the source of truth. Keep these constants in step
/// with it and bump [protocolVersion] in both places together.
library;

const int protocolVersion = 4;

/// Name of the JavaScript handler the engine posts to.
const String engineHandlerName = 'nf';

/// Global the app sets right before the bundle; the engine reads and deletes it.
const String engineConfigGlobal = '__NF_CONFIG__';

/// Payload limits enforced when validating engine messages.
abstract final class EngineLimits {
  static const int maxImages = 2000;
  static const int maxUrlLength = 4096;
  static const int maxStringLength = 1024;
  static const int maxNonceLength = 128;
  static const int maxSignals = 64;
  static const int maxApiNameLength = 64;
  static const int maxChapters = 2000;
  static const int maxChapterParts = 500;
  static const int maxListPages = 100;
  static const int maxTitleTags = 20;
  static const int maxTagLength = 40;
}

/// Message types the engine can send.
enum EngineMessageType {
  ready('READY'),
  pageAnalyzed('PAGE_ANALYZED'),
  extractionUpdated('EXTRACTION_UPDATED'),
  pickerResult('PICKER_RESULT'),
  engineError('ENGINE_ERROR');

  const EngineMessageType(this.wireName);

  final String wireName;
}

/// Commands the app sends through the engine's API function.
enum EngineCommand {
  analyze('analyze'),
  devOverlayOn('devOverlayOn'),
  devOverlayOff('devOverlayOff'),

  /// Press the page's own next / previous chapter button (v4).
  clickNext('clickNext'),
  clickPrev('clickPrev');

  const EngineCommand(this.wireName);

  final String wireName;
}
