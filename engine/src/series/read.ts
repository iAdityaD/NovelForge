/**
 * Reads a comic's home page with the series layouts (ENGINE.md §6.2):
 * the first layout whose title and chapter rows fit the page wins. Also
 * finds the series page from one of its chapters, so "Add to library"
 * works from anywhere. Pure apart from reading the document.
 */

import { parseChapterNumber, parseChapterNumberFromUrl } from '../extract/meta/chapter_number';
import { hostOf, siteOf, toAbsoluteUrl, withoutHash } from '../util/url';
import {
  fillSeriesPath,
  matchesSelector,
  queryAll,
  queryFirst,
  safePattern,
  type FullListSpec,
  type SeriesLayout,
} from './layout';

export interface SeriesChapter {
  readonly url: string;
  readonly label: string;
  readonly number: number | null;
  readonly locked: boolean;
}

export interface SeriesListing {
  readonly layoutId: string;
  readonly title: string;
  readonly cover: string | null;
  /** The chapters drawn on the page, in the site's order, one per URL. */
  readonly chapters: readonly SeriesChapter[];
  /** The page may show only part of the list: the app should fetch the rest (see full_list.ts). */
  readonly partial: boolean;
}

function cleanText(text: string | null | undefined): string {
  return (text ?? '').replace(/\s+/g, ' ').trim();
}

/** Text of [element] without what [noise] matches inside it. */
function textWithout(element: Element, noise: string | undefined): string {
  if (noise === undefined) return cleanText(element.textContent);
  const copy = element.cloneNode(true) as Element;
  for (const child of queryAll(copy, noise)) child.remove();
  return cleanText(copy.textContent);
}

/** [url] is one of the series' own chapters, for layouts that say where those live. */
export function isOwnChapter(layout: SeriesLayout, url: string, seriesUrl: string): boolean {
  if (layout.chapterPath === undefined) return true;
  const prefix = fillSeriesPath(layout.chapterPath, seriesUrl);
  return prefix !== null && new URL(url).pathname.startsWith(prefix);
}

function isSkipped(layout: SeriesLayout, row: Element): boolean {
  if (layout.skip === undefined) return false;
  const pattern = safePattern(layout.skip.pattern);
  return pattern !== null && queryAll(row, layout.skip.selector).some((element) => pattern.test(element.textContent ?? ''));
}

function onHomePath(layout: SeriesLayout, pageUrl: string): boolean {
  if (layout.homePath === undefined) return true;
  try {
    return safePattern(layout.homePath)?.test(new URL(pageUrl).pathname) ?? false;
  } catch {
    return false;
  }
}

function hostAllowed(layout: SeriesLayout, url: string): boolean {
  if (layout.hosts === undefined) return true;
  const host = hostOf(url);
  return layout.hosts.some((allowed) => host === allowed || host.endsWith(`.${allowed}`));
}

function detected(document: Document, layout: SeriesLayout): boolean {
  if (layout.detect === undefined) return true;
  return layout.detect.some((selector) => queryFirst(document, selector) !== null);
}

/** The layout applies to this page at all (host and detect marks). */
export function layoutApplies(document: Document, layout: SeriesLayout, pageUrl: string): boolean {
  return hostAllowed(layout, pageUrl) && detected(document, layout);
}

function numberFrom(layout: SeriesLayout, row: Element, url: string, label: string): number | null {
  if (layout.numberAttribute !== undefined) {
    const raw = row.getAttribute(layout.numberAttribute) ?? '';
    const value = Number.parseFloat(raw);
    if (Number.isFinite(value)) return value;
  }
  const pattern = safePattern(layout.numberPattern);
  if (pattern !== null) {
    const match = pattern.exec(url);
    if (match?.[1] !== undefined) {
      const value = Number.parseFloat(match[2] ? `${match[1]}.${match[2]}` : match[1]);
      if (Number.isFinite(value)) return value;
    }
  }
  return parseChapterNumber(label) ?? parseChapterNumberFromUrl(url);
}

/**
 * The chapter rows [rowsSelector] finds under [root], one per URL, in
 * order. Links to other sites are dropped: a chapter list is the site's own.
 */
export function readRows(
  root: ParentNode,
  layout: SeriesLayout,
  baseUrl: string,
  rowsSelector: string = layout.rows,
): SeriesChapter[] {
  const site = siteOf(baseUrl);
  const seen = new Set<string>();
  const chapters: SeriesChapter[] = [];
  for (const row of queryAll(root, rowsSelector)) {
    if (isSkipped(layout, row)) continue;
    const anchor = row.matches('a[href]') ? row : queryFirst(row, layout.link ?? 'a[href]');
    const href = anchor?.getAttribute('href');
    if (!href) continue;
    const absolute = toAbsoluteUrl(href, baseUrl);
    if (absolute === null || !/^https?:/.test(absolute)) continue;
    const url = withoutHash(absolute);
    if (siteOf(url) !== site || seen.has(url) || !isOwnChapter(layout, url, baseUrl)) continue;
    seen.add(url);
    const labelElement = layout.label !== undefined ? queryFirst(row, layout.label) : null;
    const label = textWithout(labelElement ?? anchor ?? row, layout.labelNoise).slice(0, 200);
    const locked =
      layout.locked !== undefined && (matchesSelector(row, layout.locked) || queryFirst(row, layout.locked) !== null);
    chapters.push({ url, label, number: numberFrom(layout, row, url, label), locked });
  }
  return chapters;
}

function needsFetch(spec: FullListSpec): boolean {
  return spec.kind !== 'visible';
}

/** What [layout] reads on [document], or null when it does not fit the page. */
export function readWithLayout(document: Document, layout: SeriesLayout, pageUrl: string): SeriesListing | null {
  if (!layoutApplies(document, layout, pageUrl) || !onHomePath(layout, pageUrl)) return null;
  const titleElement = queryFirst(document, layout.title);
  const title = titleElement === null ? '' : textWithout(titleElement, layout.titleNoise).slice(0, 200);
  if (title === '') return null;
  const chapters = readRows(document, layout, pageUrl);
  const fetchable = layout.fullList.some(needsFetch);
  // A list that loads after the page (Madara's empty holder) still fits,
  // but only for layouts that name the theme or the home page's address.
  const sure = layout.detect !== undefined || layout.homePath !== undefined;
  if (chapters.length === 0 && !(fetchable && sure)) return null;
  const coverElement = queryFirst(document, layout.cover);
  const coverRaw =
    coverElement?.getAttribute('data-src') ??
    coverElement?.getAttribute('data-lazy-src') ??
    coverElement?.getAttribute('src') ??
    coverElement?.getAttribute('content') ??
    null;
  const cover = coverRaw ? toAbsoluteUrl(coverRaw, pageUrl) : null;
  return { layoutId: layout.id, title, cover, chapters, partial: fetchable };
}

/** The first layout in [layouts] that fits the page, in order. */
export function readSeries(
  document: Document,
  pageUrl: string,
  layouts: readonly SeriesLayout[],
): { readonly layout: SeriesLayout; readonly listing: SeriesListing } | null {
  for (const layout of layouts) {
    const listing = readWithLayout(document, layout, pageUrl);
    if (listing !== null) return { layout, listing };
  }
  return null;
}

/**
 * The series page of the chapter page [pageUrl], from the first layout
 * that applies and finds it, or null. Only same-site links are returned.
 */
export function seriesUrlFor(document: Document, pageUrl: string, layouts: readonly SeriesLayout[]): string | null {
  const site = siteOf(pageUrl);
  for (const layout of layouts) {
    if (!layoutApplies(document, layout, pageUrl)) continue;
    const links = queryAll(document, layout.seriesLink);
    for (const link of links) {
      const url = toAbsoluteUrl(link.getAttribute('href') ?? '', pageUrl);
      if (url !== null && siteOf(url) === site && withoutHash(url) !== withoutHash(pageUrl)) return withoutHash(url);
    }
    const pattern = safePattern(layout.seriesPath);
    if (pattern !== null) {
      try {
        const parsed = new URL(pageUrl);
        const match = pattern.exec(parsed.pathname);
        if (match?.[1] !== undefined && match[1] !== parsed.pathname) return `${parsed.origin}${match[1]}`;
      } catch {
        // Not a URL; try the next layout.
      }
    }
  }
  return null;
}
