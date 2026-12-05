/**
 * Chapter links grouped by series (ENGINE.md §2.1). A series page links
 * many chapters of one series; a site home or a "latest updates" list
 * links one or two chapters each of many series; a chapter page is itself
 * one of the chapters of the series it links. Pure apart from reading
 * anchors.
 */

import { parseChapterNumber } from '../extract/meta/chapter_number';
import { hostOf } from '../util/url';

/** A path segment that names a chapter, alone or with its number. */
const CHAPTER_SEGMENT = /^(?:chapter|chap|ch|episode|ep|c)(?:[-_.]?\d.*)?$/i;
const HAS_DIGIT = /\d/;

export interface ChapterLinkStats {
  /** Distinct same-site chapter URLs (by text or by URL). */
  readonly total: number;
  /** Series (by URL) that have at least one chapter link. */
  readonly seriesCount: number;
  /** Chapter links of the series with the most. */
  readonly largestSeries: number;
  /** The page is itself a chapter of the largest series. */
  readonly pageIsChapter: boolean;
  /** The page's own path is the largest series' path (a series page). */
  readonly pageIsSeries: boolean;
}

const EMPTY: ChapterLinkStats = {
  total: 0,
  seriesCount: 0,
  largestSeries: 0,
  pageIsChapter: false,
  pageIsSeries: false,
};

function pathSegments(url: URL): string[] {
  return url.pathname
    .split('/')
    .filter((segment) => segment.length > 0)
    .map((segment) => {
      try {
        return decodeURIComponent(segment);
      } catch {
        return segment;
      }
    });
}

/**
 * The series a chapter URL belongs to: its path up to the chapter part.
 * `/manga/x/chapter-12` → `/manga/x`; `/title/x/chapter/ab12` → `/title/x`;
 * `/x/chapter-1-intro.html` → `/x`. Null when the URL names no chapter.
 */
export function seriesKeyOf(url: string): string | null {
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    return null;
  }
  const segments = pathSegments(parsed);
  // The first segment, from the end, that names a chapter.
  for (let index = segments.length - 1; index >= 1; index--) {
    const segment = (segments[index] ?? '').replace(/\.html?$/i, '');
    if (CHAPTER_SEGMENT.test(segment) && (HAS_DIGIT.test(segment) || index < segments.length - 1)) {
      return `${parsed.host}/${segments.slice(0, index).join('/')}`.toLowerCase();
    }
  }
  return null;
}

/** The series key a page would have if it were the series page itself. */
export function ownSeriesKey(url: string): string | null {
  try {
    const parsed = new URL(url);
    const segments = pathSegments(parsed);
    if (segments.length === 0) return null;
    const last = segments.length - 1;
    segments[last] = (segments[last] ?? '').replace(/\.html?$/i, '');
    return `${parsed.host}/${segments.join('/')}`.toLowerCase();
  } catch {
    return null;
  }
}

/**
 * Whether a page's own key names the same series as a chapter group:
 * equal, or the same last segment (`/manga/x` and `/chapter/x`).
 */
export function sameSeries(pageKey: string | null, groupKey: string): boolean {
  if (pageKey === null) return false;
  if (pageKey === groupKey) return true;
  const last = (key: string): string => key.slice(key.lastIndexOf('/') + 1);
  const pageHost = pageKey.slice(0, pageKey.indexOf('/'));
  const groupHost = groupKey.slice(0, groupKey.indexOf('/'));
  return pageHost === groupHost && last(pageKey).length >= 3 && last(pageKey) === last(groupKey);
}

/** Groups chapter-link URLs by series. Exported for tests. */
export function statsOfChapterUrls(urls: readonly string[], pageUrl: string): ChapterLinkStats {
  const groups = new Map<string, number>();
  for (const url of new Set(urls)) {
    const key = seriesKeyOf(url);
    if (key === null) continue;
    groups.set(key, (groups.get(key) ?? 0) + 1);
  }
  if (groups.size === 0) return EMPTY;
  let largestKey = '';
  let largest = 0;
  for (const [key, count] of groups) {
    if (count > largest) {
      largest = count;
      largestKey = key;
    }
  }
  let total = 0;
  for (const count of groups.values()) total += count;
  return {
    total,
    seriesCount: groups.size,
    largestSeries: largest,
    pageIsChapter: seriesKeyOf(pageUrl) === largestKey,
    pageIsSeries: sameSeries(ownSeriesKey(pageUrl), largestKey),
  };
}

/** Reads the page's same-site chapter links and groups them. */
export function chapterLinkStats(document: Document, pageUrl: string): ChapterLinkStats {
  const host = hostOf(pageUrl);
  const page = pageUrl.split('#')[0];
  const urls: string[] = [];
  document.querySelectorAll('a[href]').forEach((anchor) => {
    let url: URL;
    try {
      url = new URL(anchor.getAttribute('href') ?? '', document.baseURI || pageUrl);
    } catch {
      return;
    }
    if (!/^https?:$/.test(url.protocol) || url.host !== host) return;
    url.hash = '';
    const href = url.toString();
    if (href === page) return;
    const text = (anchor.textContent ?? '').trim();
    // A link counts when its URL names a chapter; its text alone is not
    // enough to tell which series it belongs to.
    if (seriesKeyOf(href) === null && (text.length > 80 || parseChapterNumber(text) === null)) return;
    urls.push(href);
  });
  return statsOfChapterUrls(urls, pageUrl);
}
