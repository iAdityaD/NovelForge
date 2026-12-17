/** Normalized results of analysing a page (ARCHITECTURE.md, Normalized models). */

import type { Pagination } from './extract/nav/pagination';
import type { LearnedRecipe } from './recipes/learn';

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
  /** No next link, but a next button the engine can press. */
  readonly nextClick?: true;
  readonly prevClick?: true;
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
  /** The chapter is split over several pages (each with some images). */
  readonly pagination?: Pagination;
  readonly containerSelector?: string;
  readonly unsupportedReason?: 'canvas';
}

export interface TextExtraction {
  /** Sanitized HTML: only p, h1-h4, em, strong, br, img, blockquote, hr. */
  readonly html: string;
  readonly paragraphCount: number;
  /** Where the series and chapter are, for reader mode (v9). */
  readonly titleName?: string;
  readonly chapterLabel?: string;
  readonly chapterNumber?: number;
  readonly nav?: ChapterNavigation;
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
  /** Other pages of the chapter list, in order (page 2 onwards). */
  readonly listPages?: readonly string[];
  /** Genres and tags linked from the series page. */
  readonly tags?: readonly string[];
  /** Numbered buttons that load other list pages in place (v6). */
  readonly pager?: { readonly count: number; readonly current: number };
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
  /** A site rule was given: it matched ('applied') or not ('stale'). */
  readonly rule?: 'applied' | 'stale';
  /** v8: stable selectors the heuristics were sure about (ENGINE.md §7.2). */
  readonly learned?: LearnedRecipe;
  readonly timingMs: number;
}
