/**
 * Bridge protocol between the injected engine and the app.
 *
 * This file is the single source of truth. When it changes, update the Dart
 * mirror in app/lib/engine_host/bridge/ and bump PROTOCOL_VERSION in both.
 */

export const PROTOCOL_VERSION = 9;

/** Name of the flutter_inappwebview JavaScript handler the engine posts to. */
export const HANDLER_NAME = 'nf';

/** Global the app sets right before the bundle; the engine reads and deletes it. */
export const CONFIG_GLOBAL = '__NF_CONFIG__';

/** Limits the app enforces when validating payloads. */
export const LIMITS = {
  maxImages: 2000,
  maxUrlLength: 4096,
  maxStringLength: 1024,
  maxNonceLength: 128,
  maxSignals: 64,
  maxApiNameLength: 64,
  maxChapters: 2000,
  maxChapterParts: 500,
  maxListPages: 100,
  maxTitleTags: 20,
  maxTagLength: 40,
  maxSelectorLength: 512,
  /** v9: sanitized chapter text for reader mode, in characters. */
  maxTextHtmlLength: 600_000,
} as const;

export type MessageType =
  | 'READY'
  | 'PAGE_ANALYZED'
  | 'EXTRACTION_UPDATED'
  | 'PICKER_RESULT'
  | 'CHAPTER_LIST'
  | 'ENGINE_ERROR';

/** Configuration the app injects with the bundle on every page load. */
export interface EngineConfig {
  /** Random per-tab value; the app drops messages that do not carry it. */
  readonly tabNonce: string;
  /**
   * Random global name for the app → engine API. Calls must also pass
   * [tabNonce], so a page script that finds the function cannot use it.
   */
  readonly apiName: string;
}

/**
 * Commands the app can send through the API function, as
 * `api(nonce, command, argument?)`.
 *
 * v5: `setRule` (argument: WireSiteRule or null) applies the host's site
 * rule and re-analyses; `pickerStart` (argument: 'content' | 'next' |
 * 'prev'), `pickerGrow`, `pickerShrink` and `pickerStop` drive the
 * "Fix this page" picker, which answers with PICKER_RESULT.
 *
 * v6: `collectChapters` presses through a series page's numbered chapter
 * list buttons (`title.pager`) and answers with CHAPTER_LIST.
 */
export type EngineCommand =
  | 'analyze'
  | 'devOverlayOn'
  | 'devOverlayOff'
  | 'clickNext'
  | 'clickPrev'
  | 'setRule'
  | 'pickerStart'
  | 'pickerGrow'
  | 'pickerShrink'
  | 'pickerStop'
  | 'collectChapters'
  /**
   * v7: bring the next page that has no image yet near the screen, so a
   * reader that only creates images when you get close loads it. Sent by
   * the reader while the extraction has pending pages.
   */
  | 'loadPending'
  /**
   * v8: the host's learned recipe (argument: WireRecipe or null), tried
   * before the built-in theme recipes; re-analyses (ENGINE.md §7.2).
   */
  | 'setRecipe';

export const ENGINE_COMMANDS: readonly EngineCommand[] = [
  'analyze',
  'devOverlayOn',
  'devOverlayOff',
  'clickNext',
  'clickPrev',
  'setRule',
  'pickerStart',
  'pickerGrow',
  'pickerShrink',
  'pickerStop',
  'collectChapters',
  'loadPending',
  'setRecipe',
];

/** A site rule as the app sends it (v5); every field is a CSS selector. */
export interface WireSiteRule {
  readonly content?: string;
  readonly next?: string;
  readonly prev?: string;
}

/**
 * A learned recipe (v8): stable selectors for the pages' container, the
 * next / previous links and a series' chapter list. Sent by the engine in
 * PAGE_ANALYZED when the heuristics were sure, and back by the app with
 * `setRecipe` once the host's pages agree.
 */
export interface WireRecipe {
  readonly pages?: string;
  readonly next?: string;
  readonly prev?: string;
  readonly chapters?: string;
}

/** Every chapter of a series gathered from its list pages (v6). */
export interface ChapterListPayload {
  readonly url: string;
  /** Newest first, ≤ maxChapters. */
  readonly chapters: readonly WireTitleChapter[];
  /** False when a list page did not load. */
  readonly complete: boolean;
}

/** What the picker has selected (v5). */
export interface PickerResultPayload {
  readonly step: 'content' | 'next' | 'prev';
  readonly selector: string | null;
  readonly imageCount: number;
  readonly label: string;
  readonly href?: string;
}

export interface ReadyPayload {
  readonly engineVersion: string;
  readonly url: string;
}

export interface EngineErrorPayload {
  readonly message: string;
  readonly stage: string;
}

export type WireKind = 'chapter_images' | 'chapter_text' | 'title_details' | 'listing' | 'other';

export type WireDropReason =
  | 'ad_container'
  | 'ad_host'
  | 'ad_size'
  | 'external_link'
  | 'tiny'
  | 'placeholder'
  | 'duplicate';

export interface WirePage {
  readonly index: number;
  readonly url: string;
  readonly width?: number;
  readonly height?: number;
  readonly uncertain: boolean;
}

export interface WireDropped {
  readonly url: string;
  readonly reason: WireDropReason;
}

export interface WireNavLink {
  readonly url: string;
  readonly confidence: number;
}

export interface WireExtraction {
  readonly titleName?: string;
  readonly chapterLabel?: string;
  readonly chapterNumber?: number;
  readonly pages: readonly WirePage[];
  readonly dropped: readonly WireDropped[];
  readonly pendingCount: number;
  /** Pages left out because their URL is over the length limit. */
  readonly omittedCount: number;
  readonly next?: WireNavLink;
  readonly prev?: WireNavLink;
  readonly chapterList?: WireNavLink;
  /** v4: no next/previous link, but a button the `clickNext`/`clickPrev` commands press. */
  readonly nextClick?: boolean;
  readonly prevClick?: boolean;
  /** v4: the chapter is split over several pages; urls[0] is page 1. */
  readonly pagination?: WirePagination;
  readonly unsupportedReason?: 'canvas';
}

export interface WirePagination {
  /** 1-based page the analysis ran on. */
  readonly current: number;
  readonly urls: readonly string[];
}

export interface WireTitleChapter {
  readonly url: string;
  readonly label: string;
  readonly number?: number;
}

/** Title (series) page details, newest chapter first (protocol v3). */
export interface WireTitle {
  readonly name: string;
  readonly coverUrl?: string;
  readonly chapters: readonly WireTitleChapter[];
  /** v4: the other pages of the chapter list, in order. */
  readonly listPages?: readonly string[];
  /** v4: genres and tags of the series (≤ maxTitleTags, each ≤ 40 chars). */
  readonly tags?: readonly string[];
  /**
   * v6: numbered buttons load other list pages in place (no URLs);
   * `collectChapters` gathers them. Never sent with `listPages`.
   */
  readonly pager?: { readonly count: number; readonly current: number };
}

/**
 * v9: a text chapter, sanitized to p, h1-h4, em, strong, br, img,
 * blockquote and hr. `html` is left out (and `tooLong` set) above
 * LIMITS.maxTextHtmlLength rather than cut mid-tag.
 */
export interface WireText {
  readonly html?: string;
  readonly tooLong?: true;
  readonly paragraphs: number;
  readonly titleName?: string;
  readonly chapterLabel?: string;
  readonly chapterNumber?: number;
  readonly next?: string;
  readonly prev?: string;
}

export interface PageAnalyzedPayload {
  readonly url: string;
  /** Increases with every analysis message on this page. */
  readonly seq: number;
  readonly kind: WireKind;
  readonly confidence: Readonly<Record<WireKind, number>>;
  readonly signals: readonly string[];
  readonly extraction?: WireExtraction;
  readonly textParagraphs?: number;
  /** v9: a text chapter for reader mode (only when kind is chapter_text). */
  readonly text?: WireText;
  readonly title?: WireTitle;
  /** v5: the site rule matched ('applied') or no longer does ('stale'). */
  readonly rule?: 'applied' | 'stale';
  /** v8: what this page taught about its host (ENGINE.md §7.2). */
  readonly learned?: WireRecipe;
  readonly timingMs: number;
}

/** Same page and kind as the last PAGE_ANALYZED; only the extraction changed. */
export interface ExtractionUpdatedPayload {
  readonly url: string;
  readonly seq: number;
  readonly extraction: WireExtraction;
  readonly timingMs: number;
}

export interface PayloadByType {
  READY: ReadyPayload;
  PAGE_ANALYZED: PageAnalyzedPayload;
  EXTRACTION_UPDATED: ExtractionUpdatedPayload;
  PICKER_RESULT: PickerResultPayload;
  CHAPTER_LIST: ChapterListPayload;
  ENGINE_ERROR: EngineErrorPayload;
}

export type ImplementedMessageType = keyof PayloadByType;

export interface EngineMessage<T extends ImplementedMessageType> {
  readonly v: typeof PROTOCOL_VERSION;
  readonly type: T;
  readonly tabNonce: string;
  readonly payload: PayloadByType[T];
}

export function createMessage<T extends ImplementedMessageType>(
  type: T,
  tabNonce: string,
  payload: PayloadByType[T],
): EngineMessage<T> {
  return { v: PROTOCOL_VERSION, type, tabNonce, payload };
}

/** Returns the config if `value` is a well-formed EngineConfig, else null. */
export function parseConfig(value: unknown): EngineConfig | null {
  if (typeof value !== 'object' || value === null) return null;
  const record = value as Record<string, unknown>;
  const tabNonce = record['tabNonce'];
  const apiName = record['apiName'];
  if (typeof tabNonce !== 'string' || typeof apiName !== 'string') return null;
  if (tabNonce.length < 16 || tabNonce.length > LIMITS.maxNonceLength) return null;
  if (!/^[A-Za-z_$][\w$]{11,63}$/.test(apiName)) return null;
  return { tabNonce, apiName };
}

/** Cuts a string to the protocol's maximum length. */
export function clampString(value: string, max: number = LIMITS.maxStringLength): string {
  return value.length > max ? value.slice(0, max) : value;
}
