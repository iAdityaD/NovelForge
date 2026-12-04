/**
 * Title (series) pages: name, cover and chapter list, for the library
 * (ENGINE.md 7). Pure functions over a parsed document; no layout needed.
 */

import type { TitleChapter, TitleInfo } from '../../model';
import { extractChapterLabel, parseChapterNumber, parseChapterNumberFromUrl } from '../meta/chapter_number';
import { resolveImageSource } from '../images/resolve';
import { hostOf, toAbsoluteUrl, withoutHash } from '../../util/url';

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
 * Chapter links on the page: same site, text or URL with a chapter number,
 * one per URL, newest (highest number) first.
 */
export function findChapterLinks(document: Document, pageUrl: string): TitleChapter[] {
  const host = hostOf(pageUrl);
  const page = withoutHash(pageUrl);
  const seen = new Set<string>();
  const chapters: TitleChapter[] = [];
  document.querySelectorAll('a[href]').forEach((anchor) => {
    if (chapters.length >= MAX_TITLE_CHAPTERS * 2) return;
    const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
    if (!href || hostOf(href) !== host) return;
    const url = withoutHash(href);
    if (url === page || seen.has(url)) return;
    const text = (anchor.textContent ?? '').replace(/\s+/g, ' ').trim();
    if (text.length > 120) return;
    const number = parseChapterNumber(text) ?? parseChapterNumberFromUrl(url);
    const label = extractChapterLabel(text);
    if (number === null || (label === null && !/chapter|episode|ch[-_.]?\d|ep[-_.]?\d|\/c\d+/i.test(url))) return;
    seen.add(url);
    chapters.push({ url, label: label ?? `Chapter ${number}`, number });
  });
  // Stable: equal numbers keep page order.
  return chapters
    .map((chapter, order) => ({ chapter, order }))
    .sort((a, b) => (b.chapter.number ?? 0) - (a.chapter.number ?? 0) || a.order - b.order)
    .map((entry) => entry.chapter)
    .slice(0, MAX_TITLE_CHAPTERS);
}

export function extractTitleInfo(document: Document, pageUrl: string, titleName: string | undefined): TitleInfo | undefined {
  const name = titleName ?? document.querySelector('h1')?.textContent?.replace(/\s+/g, ' ').trim() ?? '';
  if (name === '') return undefined;
  const coverUrl = findCover(document, pageUrl, name);
  return {
    name,
    ...(coverUrl ? { coverUrl } : {}),
    chapters: findChapterLinks(document, pageUrl),
  };
}
