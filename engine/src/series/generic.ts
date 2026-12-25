/**
 * The fallback for sites no layout knows (ENGINE.md §6.2): a comic's home
 * page has a run of same-site links that share one URL pattern and differ
 * only by a number (/manga/x/chapter-1, /manga/x/chapter-2...). A sidebar
 * of other comics' chapters has a different slug in each link, so it forms
 * separate, smaller runs. A page without such a run is not a comic home
 * page, however many images it has.
 */

import { parseChapterNumber, parseChapterNumberFromUrl } from '../extract/meta/chapter_number';
import { siteOf, toAbsoluteUrl, withoutHash } from '../util/url';
import type { SeriesChapter, SeriesListing } from './read';

/** Fewest distinct numbered chapters that make a run a chapter list. */
export const MIN_RUN = 3;

/** The pattern of a path: every number becomes #. Null when it has none. */
export function pathPattern(url: string): string | null {
  try {
    const parsed = new URL(url);
    const path = parsed.pathname.replace(/\/+$/, '');
    if (!/\d/.test(path)) return null;
    return parsed.host + path.replace(/\d+(?:[.-]\d+)?/g, '#');
  } catch {
    return null;
  }
}

function cleanText(text: string | null | undefined): string {
  return (text ?? '').replace(/\s+/g, ' ').trim();
}

/** The longest run of chapter-like links on the page, or null. */
export function readGenericSeries(document: Document, pageUrl: string): SeriesListing | null {
  const site = siteOf(pageUrl);
  const ownPattern = pathPattern(pageUrl);
  const runs = new Map<string, SeriesChapter[]>();
  const seen = new Set<string>();
  for (const anchor of Array.from(document.querySelectorAll('a[href]'))) {
    const absolute = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
    if (absolute === null || !/^https?:/.test(absolute)) continue;
    const url = withoutHash(absolute);
    if (seen.has(url) || siteOf(url) !== site) continue;
    const pattern = pathPattern(url);
    if (pattern === null) continue;
    seen.add(url);
    const label = cleanText(anchor.textContent).slice(0, 200);
    const chapter: SeriesChapter = {
      url,
      label,
      number: parseChapterNumber(label) ?? parseChapterNumberFromUrl(url),
      locked: false,
    };
    const run = runs.get(pattern) ?? [];
    run.push(chapter);
    runs.set(pattern, run);
  }
  let best: SeriesChapter[] = [];
  for (const [pattern, run] of runs) {
    // On a chapter page the page itself is one of the run: not a home page.
    if (pattern === ownPattern) continue;
    const numbers = new Set(run.map((chapter) => chapter.number).filter((number) => number !== null));
    if (numbers.size >= MIN_RUN && run.length > best.length) best = run;
  }
  if (best.length === 0) return null;
  const title = cleanText(document.querySelector('h1')?.textContent ?? document.title).slice(0, 200);
  if (title === '') return null;
  const cover = document.querySelector('meta[property="og:image"]')?.getAttribute('content') ?? null;
  return {
    layoutId: 'generic',
    title,
    cover: cover ? toAbsoluteUrl(cover, pageUrl) : null,
    chapters: best,
    partial: false,
  };
}
