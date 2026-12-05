/**
 * Title (series) pages: name, cover and chapter list, for the library
 * (ENGINE.md 7). Pure functions over a parsed document; no layout needed.
 */

import type { TitleChapter, TitleInfo } from '../../model';
import { ownSeriesKey, seriesKeyOf } from '../../classify/chapter_links';
import { extractChapterLabel, parseChapterNumber, parseChapterNumberFromUrl } from '../meta/chapter_number';
import { resolveImageSource } from '../images/resolve';
import { hostOf, toAbsoluteUrl, withoutHash } from '../../util/url';
import { findChapterPager } from './chapter_pager';

/** Most chapters kept from one title page. */
export const MAX_TITLE_CHAPTERS = 2000;

const COVER_HINT = /cover|poster|thumb|summary_image|series-image|manga-image|info-image/i;

function attributesOf(element: Element): Map<string, string> {
  const map = new Map<string, string>();
  for (const attribute of Array.from(element.attributes)) map.set(attribute.name.toLowerCase(), attribute.value);
  return map;
}

/** Decoded size, unless that is a lazy loader's tiny placeholder. */
function sizeOf(image: HTMLImageElement): { width: number; height: number } {
  if (image.naturalWidth > 16 && image.naturalHeight > 16) {
    return { width: image.naturalWidth, height: image.naturalHeight };
  }
  return {
    width: Number(image.getAttribute('width')) || 0,
    height: Number(image.getAttribute('height')) || 0,
  };
}

/** Score for an image being the series cover; null when it can't be. */
export function coverScore(input: {
  readonly width: number;
  readonly height: number;
  readonly hint: string;
  readonly altMatchesTitle: boolean;
  readonly insideLink: boolean;
  readonly domIndex: number;
}): number | null {
  const { width, height } = input;
  const known = width > 0 && height > 0;
  if (known && (width < 80 || height < 100)) return null;
  const portrait = known && height >= width * 1.15 && height <= width * 2.2;
  if (known && !portrait && !COVER_HINT.test(input.hint)) return null;
  let score = 0;
  if (portrait) score += 2;
  if (COVER_HINT.test(input.hint)) score += 3;
  if (input.altMatchesTitle) score += 3;
  // Covers of *other* series in sidebars are links to those series.
  if (input.insideLink) score -= 2;
  return score - input.domIndex * 0.01;
}

function findCover(document: Document, pageUrl: string, titleName: string): string | undefined {
  const ogImage = document.querySelector('meta[property="og:image"], meta[name="og:image"]')?.getAttribute('content');
  const og = ogImage ? toAbsoluteUrl(ogImage.trim(), pageUrl) : null;

  const name = titleName.toLowerCase();
  let best: { url: string; score: number } | undefined;
  Array.from(document.querySelectorAll('img')).forEach((element, domIndex) => {
    const image = element as HTMLImageElement;
    const source = resolveImageSource(attributesOf(image), image.currentSrc ?? '');
    const url = source.url ? toAbsoluteUrl(source.url, pageUrl) : null;
    if (!url) return;
    const hint = [image.className, image.id, image.parentElement?.className ?? '', url].join(' ');
    const alt = (image.getAttribute('alt') ?? '').toLowerCase();
    const score = coverScore({
      ...sizeOf(image),
      hint,
      altMatchesTitle: name !== '' && alt.includes(name),
      insideLink: image.closest('a') !== null && !(name !== '' && alt.includes(name)),
      domIndex,
    });
    if (score !== null && score >= 2 && (best === undefined || score > best.score)) best = { url, score };
  });
  return best?.url ?? og ?? undefined;
}

/**
 * Text with a space between child elements, so `<span>Ch. 27</span><span>2
 * months ago</span>` reads "Ch. 27 2 months ago" and not "Ch. 272 months ago".
 */
export function spacedText(element: Element): string {
  const parts: string[] = [];
  const walk = (node: Node): void => {
    node.childNodes.forEach((child) => {
      if (child.nodeType === 3) parts.push(child.textContent ?? '');
      else if (child.nodeType === 1) {
        parts.push(' ');
        walk(child);
        parts.push(' ');
      }
    });
  };
  walk(element);
  return parts.join('').replace(/\s+/g, ' ').trim();
}

/**
 * When most chapter links belong to one series (by URL, §2.1), drops the
 * others: a sidebar of other series' latest chapters is not this series'
 * list. Links whose URL names no series are kept.
 */
function ownSeriesOnly(chapters: TitleChapter[]): TitleChapter[] {
  const counts = new Map<string, number>();
  for (const chapter of chapters) {
    const key = seriesKeyOf(chapter.url);
    if (key !== null) counts.set(key, (counts.get(key) ?? 0) + 1);
  }
  let main: string | null = null;
  let most = 0;
  for (const [key, count] of counts) {
    if (count > most) {
      most = count;
      main = key;
    }
  }
  if (main === null || most < chapters.length / 2) return chapters;
  const parentOf = (key: string): string => key.slice(0, key.lastIndexOf('/'));
  return chapters.filter((chapter) => {
    const key = seriesKeyOf(chapter.url);
    if (key !== null) return key === main;
    // A link to another series' own page next to this one ("Chapter 174"
    // on a recommendation card) is not this series' chapter.
    const asSeries = ownSeriesKey(chapter.url);
    return asSeries === null || asSeries === main || parentOf(asSeries) !== parentOf(main);
  });
}

/**
 * Chapter links on the page (or inside [root], a recipe's chapter list):
 * same site, text or URL with a chapter number, one per URL, newest
 * (highest number) first.
 */
export function findChapterLinks(document: Document, pageUrl: string, root: ParentNode = document): TitleChapter[] {
  const host = hostOf(pageUrl);
  const page = withoutHash(pageUrl);
  const seen = new Set<string>();
  const chapters: TitleChapter[] = [];
  root.querySelectorAll('a[href]').forEach((anchor) => {
    if (chapters.length >= MAX_TITLE_CHAPTERS * 2) return;
    const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
    if (!href || hostOf(href) !== host) return;
    const url = withoutHash(href);
    if (url === page || seen.has(url)) return;
    const text = spacedText(anchor);
    if (text.length > 120) return;
    const number = parseChapterNumber(text) ?? parseChapterNumberFromUrl(url);
    const label = extractChapterLabel(text);
    if (number === null || (label === null && !/chapter|episode|ch[-_.]?\d|ep[-_.]?\d|\/c\d+/i.test(url))) return;
    seen.add(url);
    chapters.push({ url, label: label ?? `Chapter ${number}`, number });
  });
  return sortChapters(ownSeriesOnly(chapters));
}

/** Newest (highest number) first; equal numbers keep their order. */
export function sortChapters(chapters: readonly TitleChapter[]): TitleChapter[] {
  return chapters
    .map((chapter, order) => ({ chapter, order }))
    .sort((a, b) => (b.chapter.number ?? 0) - (a.chapter.number ?? 0) || a.order - b.order)
    .map((entry) => entry.chapter)
    .slice(0, MAX_TITLE_CHAPTERS);
}

export function extractTitleInfo(
  document: Document,
  pageUrl: string,
  titleName: string | undefined,
  chapterRoot: ParentNode = document,
): TitleInfo | undefined {
  const name = titleName ?? document.querySelector('h1')?.textContent?.replace(/\s+/g, ' ').trim() ?? '';
  if (name === '') return undefined;
  const coverUrl = findCover(document, pageUrl, name);
  const tags = findTags(document, pageUrl);
  const chapters = findChapterLinks(document, pageUrl, chapterRoot);
  const pager = findChapterPager(document, pageUrl, new Set(chapters.map((chapter) => chapter.url)))?.pager;
  return {
    name,
    ...(coverUrl ? { coverUrl } : {}),
    chapters,
    ...(tags.length > 0 ? { tags } : {}),
    ...(pager ? { pager } : {}),
  };
}

/** Most tags kept from one title page. */
export const MAX_TITLE_TAGS = 20;

/** A path segment or query key that names a genre or tag listing. */
const TAG_PATH = /(^|\/|[?&])([a-z]+[-_])?(genres?|tags?|categor(y|ies)|themes?|demographics?)(\/|$|=)/i;

/** Menus list every genre of the site, not this series'. */
const MENU_AREA = 'nav, header, footer, aside, [role="navigation"], [role="menu"], .menu, .dropdown, .navbar, .sidebar';

/** Whether [path] (path plus query) is a link to one genre or tag. */
export function isTagLink(path: string): boolean {
  const match = TAG_PATH.exec(path);
  if (match === null) return false;
  // "/genres" alone is the list of all genres; one genre has more after it.
  const rest = path.slice(match.index + match[0].length).replace(/^[/=]+/, '');
  return rest.length > 0;
}

/**
 * Genre and tag links of the series: same site, pointing at a genre or tag
 * listing, outside site menus. A page whose "tags" run past the cap is a
 * genre directory, not a series' tags, and gives none.
 */
export function findTags(document: Document, pageUrl: string): string[] {
  const host = hostOf(pageUrl);
  const seen = new Set<string>();
  const tags: string[] = [];
  for (const anchor of Array.from(document.querySelectorAll('a[href]'))) {
    if (anchor.closest(MENU_AREA) !== null) continue;
    const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
    if (!href || hostOf(href) !== host) continue;
    const url = new URL(href);
    if (!isTagLink(url.pathname + url.search)) continue;
    const text = (anchor.textContent ?? '').replace(/\s+/g, ' ').replace(/^[#,\s]+|[,\s]+$/g, '').trim();
    if (text.length === 0 || text.length > 30) continue;
    const key = text.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    tags.push(text);
  }
  return tags.length > MAX_TITLE_TAGS ? [] : tags;
}
