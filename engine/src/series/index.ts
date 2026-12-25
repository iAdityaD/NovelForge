/**
 * Series pages (ENGINE.md §6.2): the layout bank first, then the generic
 * run-of-links detector. Not wired into the bridge yet; the app side
 * follows (DECISIONS D36).
 */

import { SERIES_LAYOUTS } from './bank';
import { readGenericSeries } from './generic';
import type { SeriesLayout } from './layout';
import { readSeries, type SeriesListing } from './read';

export interface SeriesResult {
  readonly listing: SeriesListing;
  /** The layout that read it; null for the generic detector. */
  readonly layout: SeriesLayout | null;
}

/**
 * The comic home page on [document], read by the first of [layouts]
 * that fits (site layouts first, then the bank), else by the generic
 * detector. Null when the page is not a comic's home page.
 */
export function findSeries(
  document: Document,
  pageUrl: string,
  layouts: readonly SeriesLayout[] = SERIES_LAYOUTS,
): SeriesResult | null {
  const known = readSeries(document, pageUrl, layouts);
  if (known !== null) return known;
  const generic = readGenericSeries(document, pageUrl);
  return generic === null ? null : { listing: generic, layout: null };
}

export { SERIES_LAYOUTS } from './bank';
export {
  jsonRequest,
  mergeChapters,
  pagedRequest,
  pagedWalkDone,
  planFullList,
  readFullListReply,
  readJsonReply,
} from './full_list';
export { fetchFullList, type FullListResult, type ListFetcher } from './walk';
export type { ListPlan, ListRequest } from './full_list';
export type { FullListSpec, JsonListSpec, SeriesLayout } from './layout';
export { seriesUrlFor } from './read';
export type { SeriesChapter, SeriesListing } from './read';
