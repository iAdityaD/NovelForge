/** Normalized results of analysing a page (ARCHITECTURE.md, Normalized models). */

export type PageKind = 'chapter_images' | 'chapter_text' | 'title_details' | 'listing' | 'other';

export const PAGE_KINDS: readonly PageKind[] = [
  'chapter_images',
  'chapter_text',
  'title_details',
  'listing',
  'other',
];

export type DropReason =
  | 'ad_container'
  | 'ad_host'
  | 'ad_size'
  | 'external_link'
  | 'tiny'
  | 'placeholder'
  | 'duplicate';

export interface ChapterPage {
  readonly index: number;
  readonly url: string;
  readonly width?: number;
  readonly height?: number;
  /** Kept although it does not clearly match the other pages. */
  readonly uncertain: boolean;
  readonly sourceSelector: string;
}

export interface DroppedImage {
  readonly url: string;
  readonly reason: DropReason;
}

export interface NavLink {
  readonly url: string;
  readonly confidence: number;
}

export interface ChapterNavigation {
  readonly next?: NavLink;
  readonly prev?: NavLink;
  readonly chapterList?: NavLink;
}

export interface ChapterExtraction {
  readonly titleName?: string;
  readonly chapterLabel?: string;
  readonly chapterNumber?: number;
  readonly pages: readonly ChapterPage[];
  readonly dropped: readonly DroppedImage[];
  /** Images in the container whose real URL is not known yet (lazy loading). */
  readonly pendingCount: number;
  readonly nav: ChapterNavigation;
  readonly containerSelector?: string;
  readonly unsupportedReason?: 'canvas';
}

export interface TextExtraction {
  /** Sanitized HTML: only p, h1-h4, em, strong, br, img, blockquote, hr. */
  readonly html: string;
  readonly paragraphCount: number;
}

export interface TitleChapter {
  readonly url: string;
  readonly label: string;
  readonly number?: number;
}

/** What a title (series) page says about the series, for the library. */
export interface TitleInfo {
  readonly name: string;
  readonly coverUrl?: string;
  /** Newest first. */
  readonly chapters: readonly TitleChapter[];
}

export interface PageAnalysis {
  readonly url: string;
  readonly kind: PageKind;
  readonly confidence: Readonly<Record<PageKind, number>>;
  readonly signals: readonly string[];
  readonly extraction?: ChapterExtraction;
  readonly text?: TextExtraction;
  /** Only on title pages. */
  readonly title?: TitleInfo;
  readonly timingMs: number;
}
