/// Dart mirror of `engine/src/protocol.ts`.
///
/// The TypeScript file is the source of truth. Keep these constants in step
/// with it and bump [protocolVersion] in both places together.
library;

const int protocolVersion = 9;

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
  static const int maxSelectorLength = 512;

  /// v9: sanitized chapter text for reader mode, in characters.
  static const int maxTextHtmlLength = 600000;
}

/// Message types the engine can send.
enum EngineMessageType {
  ready('READY'),
  pageAnalyzed('PAGE_ANALYZED'),
  extractionUpdated('EXTRACTION_UPDATED'),
  pickerResult('PICKER_RESULT'),

  /// Every chapter gathered by pressing the list's page buttons (v6).
  chapterList('CHAPTER_LIST'),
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
  clickPrev('clickPrev'),

  /// Apply a site rule (argument: [SiteRuleWire] map or null) and
  /// re-analyse (v5).
  setRule('setRule'),

  /// "Fix this page" picker (v5). [pickerStart] takes a [PickerStep] wire
  /// name; the engine answers each change with PICKER_RESULT.
  pickerStart('pickerStart'),
  pickerGrow('pickerGrow'),
  pickerShrink('pickerShrink'),
  pickerStop('pickerStop'),

  /// Press through the chapter list's numbered page buttons and answer
  /// with CHAPTER_LIST (v6). Used on off-screen pages only.
  collectChapters('collectChapters'),

  /// Bring the next page that has no image yet near the screen, so sites
  /// that create images on approach load it (v7). The reader sends it while
  /// the extraction has pending pages.
  loadPending('loadPending'),

  /// v8: the host's learned recipe (a [LearnedRecipe.toWire] map, or
  /// null), tried before the built-in theme recipes.
  setRecipe('setRecipe');

  const EngineCommand(this.wireName);

  final String wireName;
}

/// The "Fix this page" picker steps (v5), in the order the bar shows them.
enum PickerStep {
  content('content'),
  next('next'),
  prev('prev');

  const PickerStep(this.wireName);

  final String wireName;

  static PickerStep? fromWire(Object? value) {
    for (final step in values) {
      if (step.wireName == value) return step;
    }
    return null;
  }
}
