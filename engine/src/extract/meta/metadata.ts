/** Title and chapter label (ENGINE.md 6). */

import { extractChapterLabel, parseChapterNumber, parseChapterNumberFromUrl } from './chapter_number';

export interface PageMetadata {
  readonly titleName?: string;
  readonly chapterLabel?: string;
  readonly chapterNumber?: number;
  readonly jsonLdTypes: readonly string[];
  readonly ogType?: string;
}

interface JsonLdNode {
  readonly type: string[];
  readonly name?: string;
  readonly seriesName?: string;
}

function readJsonLd(document: Document): JsonLdNode[] {
  const nodes: JsonLdNode[] = [];
  const visit = (value: unknown): void => {
    if (Array.isArray(value)) {
      value.forEach(visit);
      return;
    }
    if (typeof value !== 'object' || value === null) return;
    const record = value as Record<string, unknown>;
    if (Array.isArray(record['@graph'])) visit(record['@graph']);
    const rawType = record['@type'];
    const type = (Array.isArray(rawType) ? rawType : [rawType]).filter((item): item is string => typeof item === 'string');
    const name = typeof record['name'] === 'string' ? record['name'] : undefined;
    const series = (record['isPartOf'] ?? record['partOfSeries']) as Record<string, unknown> | undefined;
    const seriesName = typeof series?.['name'] === 'string' ? series['name'] : undefined;
    if (type.length > 0) nodes.push({ type, ...(name ? { name } : {}), ...(seriesName ? { seriesName } : {}) });
  };
  document.querySelectorAll('script[type="application/ld+json"]').forEach((script) => {
    try {
      visit(JSON.parse(script.textContent ?? ''));
    } catch {
      // Broken JSON-LD is common; ignore it.
    }
  });
  return nodes;
}

function meta(document: Document, property: string): string | undefined {
  const element = document.querySelector(`meta[property="${property}"], meta[name="${property}"]`);
  const content = element?.getAttribute('content')?.trim();
  return content ? content : undefined;
}

/** "Manga Online for Free" and the like, at the end of a search-engine title. */
const SEO_TAIL =
  /\s+(?:(?:manga|manhwa|manhua|webtoon|comics?|(?:light |web )?novel)\s+)?(?:online\s+(?:for\s+)?free|(?:read\s+)?online|for\s+free|free\s+online)$/i;

/**
 * Drops search-engine wording around a name: "Read Black Clover Manga
 * Online for Free" → "Black Clover". A leading "Read" goes only with such a
 * tail, so a title like "Read or Die" stays.
 */
export function withoutSeoWords(text: string): string {
  if (!SEO_TAIL.test(text)) return text;
  return text.replace(SEO_TAIL, '').replace(/^read\s+/i, '').trim();
}

function cleanPart(part: string): string {
  return withoutSeoWords(part)
    .replace(/\s*[-:,]?\s*(?:chapter|chap|ch|episode|ep)\.?\s*\d+(?:\.\d+)?.*$/i, '')
    .replace(/\s*(?:第\s*\d+\s*[話话章回]|\d+\s*화).*$/, '')
    .replace(/\s+-\s+.*$/, '')
    .trim();
}

/**
 * Removes the chapter part and the site name:
 * "Solo Leveling Chapter 110 - MangaSite" → "Solo Leveling",
 * "Ep. 12 - The Test | Hero Academy" → "Hero Academy".
 */
export function cleanTitle(raw: string, siteName?: string): string {
  const title = raw.replace(/\s+/g, ' ').trim();
  const site = siteName?.trim().toLowerCase();
  for (const part of title.split(/\s+[|–—]\s+/)) {
    const cleaned = cleanPart(part);
    if (cleaned !== '' && cleaned.toLowerCase() !== site) return cleaned;
  }
  return '';
}

export function readMetadata(document: Document, pageUrl: string): PageMetadata {
  const jsonLd = readJsonLd(document);
  const siteName = meta(document, 'og:site_name');
  const ogTitle = meta(document, 'og:title');
  const h1 = document.querySelector('h1')?.textContent?.trim() ?? '';
  const docTitle = document.title?.trim() ?? '';
  const selected = document.querySelector('select option[selected]')?.textContent?.trim() ?? '';

  const seriesName = jsonLd.find((node) => node.seriesName)?.seriesName;
  const titleSources = [seriesName, ogTitle, h1, docTitle].filter(
    (value): value is string => typeof value === 'string' && value.trim() !== '',
  );
  let titleName = '';
  for (const source of titleSources) {
    titleName = cleanTitle(source, siteName);
    if (titleName !== '') break;
  }

  const labelSources = [h1, docTitle, ogTitle ?? '', selected];
  let chapterLabel: string | null = null;
  let chapterNumber: number | null = null;
  for (const source of labelSources) {
    chapterLabel ??= extractChapterLabel(source);
    chapterNumber ??= parseChapterNumber(source);
  }
  chapterNumber ??= parseChapterNumberFromUrl(pageUrl);
  if (chapterLabel === null && chapterNumber !== null && /chapter|episode|ch[-_]/i.test(pageUrl)) {
    chapterLabel = `${/episode|ep[-_]/i.test(pageUrl) ? 'Episode' : 'Chapter'} ${chapterNumber}`;
  }
  const ogType = meta(document, 'og:type');

  return {
    ...(titleName ? { titleName } : {}),
    ...(chapterLabel ? { chapterLabel } : {}),
    ...(chapterNumber !== null ? { chapterNumber } : {}),
    jsonLdTypes: jsonLd.flatMap((node) => node.type),
    ...(ogType ? { ogType } : {}),
  };
}
