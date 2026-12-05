/** Weighted heuristic page classifier (ENGINE.md 2). Pure. */

import { PAGE_KINDS, type PageKind } from '../model';
import { WEIGHTS } from './weights';

export interface PageFeatures {
  /** Chapter pages kept by the image extractor (not uncertain). */
  readonly confidentPages: number;
  readonly canvasPages: number;
  readonly urlHasChapterKeyword: boolean;
  readonly hasNavigation: boolean;
  readonly hasChapterSelect: boolean;
  readonly titleHasChapter: boolean;
  readonly mainTextLength: number;
  readonly mainParagraphs: number;
  readonly mainLinkDensity: number;
  /** Distinct same-site chapter links (by URL or label). */
  readonly chapterLinkCount: number;
  /** Chapter links of the series with the most (§2.1). */
  readonly seriesChapterLinks: number;
  /** How many series the chapter links belong to. */
  readonly linkedSeriesCount: number;
  /** The page's URL is that series' page. */
  readonly pageIsSeries: boolean;
  /** The page's URL is one of that series' chapters. */
  readonly pageIsChapter: boolean;
  /** Links wrapping a thumbnail image, pointing to distinct pages. */
  readonly thumbnailLinkCount: number;
  readonly jsonLdTypes: readonly string[];
}

const clamp01 = (value: number): number => Math.max(0, Math.min(1, value));

export function scoreKinds(features: PageFeatures): Record<PageKind, number> {
  const pages = clamp01(Math.max(features.confidentPages, features.canvasPages) / 6);
  const url = features.urlHasChapterKeyword ? 1 : 0;
  const nav = features.hasNavigation ? 1 : 0;
  const titleChapter = features.titleHasChapter ? 1 : 0;
  const longText = features.mainTextLength > 2500 && features.mainParagraphs >= 8 ? 1 : 0;
  // One series' chapters make a series page; a few chapters each of many
  // series make a site home or an updates list.
  const seriesLinks = clamp01(features.seriesChapterLinks / 12);
  // ... unless one series has nearly all of them (a sidebar of other
  // series' latest chapters next to a long chapter list).
  const dominance = features.chapterLinkCount > 0 ? features.seriesChapterLinks / features.chapterLinkCount : 0;
  const manySeries = clamp01((features.linkedSeriesCount - 2) / 6) * (1 - dominance);
  const ownSeries = features.pageIsSeries ? 1 : 0;
  const ownChapter = features.pageIsChapter ? 1 : 0;
  const ld = new Set(features.jsonLdTypes.map((type) => type.toLowerCase()));
  const ci = WEIGHTS.chapterImages;
  const ct = WEIGHTS.chapterText;
  const td = WEIGHTS.titleDetails;
  const li = WEIGHTS.listing;

  return {
    chapter_images:
      ci.bias + ci.pages * pages + ci.urlKeyword * url + ci.navigation * nav +
      ci.chapterSelect * (features.hasChapterSelect ? 1 : 0) + ci.titleChapter * titleChapter +
      ci.ownChapter * ownChapter +
      ci.longText * longText + (ld.has('comicissue') ? 1 : 0),
    chapter_text:
      ct.bias + ct.text * clamp01(features.mainTextLength / 3000) +
      ct.paragraphs * clamp01(features.mainParagraphs / 12) + ct.urlKeyword * url +
      ct.navigation * nav + ct.titleChapter * titleChapter + ct.pages * pages + ct.ownChapter * ownChapter +
      ct.ownSeries * ownSeries * seriesLinks +
      ct.linkDensity * features.mainLinkDensity + (ld.has('chapter') ? 1 : 0),
    title_details:
      td.bias + td.seriesLinks * seriesLinks + td.ownSeries * ownSeries + td.ownChapter * ownChapter +
      td.manySeries * manySeries + td.urlKeyword * url + td.navigation * nav + td.pages * pages +
      (ld.has('book') || ld.has('creativeworkseries') || ld.has('comicseries') ? 1 : 0),
    listing:
      li.bias + li.thumbnailLinks * clamp01(features.thumbnailLinkCount / 12) +
      li.manySeries * manySeries + li.pages * pages,
    other: WEIGHTS.other.bias,
  };
}

/** Softmax over the scores, rounded to two decimals. */
export function toConfidences(scores: Record<PageKind, number>): Record<PageKind, number> {
  const exps = PAGE_KINDS.map((kind) => Math.exp(scores[kind] / WEIGHTS.temperature));
  const total = exps.reduce((sum, value) => sum + value, 0);
  const result = {} as Record<PageKind, number>;
  PAGE_KINDS.forEach((kind, index) => {
    result[kind] = Math.round(((exps[index] ?? 0) / total) * 100) / 100;
  });
  return result;
}

export function topKind(confidences: Record<PageKind, number>): PageKind {
  return PAGE_KINDS.reduce((best, kind) => (confidences[kind] > confidences[best] ? kind : best), 'other');
}

/** Human-readable signals for the developer overlay. */
export function describeSignals(features: PageFeatures): string[] {
  const signals: string[] = [];
  if (features.confidentPages > 0) signals.push(`pages:${features.confidentPages}`);
  if (features.canvasPages > 0) signals.push(`canvas:${features.canvasPages}`);
  if (features.urlHasChapterKeyword) signals.push('url:chapter');
  if (features.hasNavigation) signals.push('nav');
  if (features.hasChapterSelect) signals.push('chapter_select');
  if (features.titleHasChapter) signals.push('title:chapter');
  if (features.mainTextLength > 0) signals.push(`text:${features.mainTextLength}`);
  if (features.chapterLinkCount > 0) {
    signals.push(`chapter_links:${features.chapterLinkCount}`);
    signals.push(`series:${features.linkedSeriesCount}/max ${features.seriesChapterLinks}`);
  }
  if (features.pageIsSeries) signals.push('url:series_of_links');
  if (features.pageIsChapter) signals.push('url:chapter_of_links');
  if (features.thumbnailLinkCount > 0) signals.push(`thumbnail_links:${features.thumbnailLinkCount}`);
  return signals;
}
