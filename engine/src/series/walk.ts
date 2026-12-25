/**
 * Runs the plans of full_list.ts in order until one gives chapters. The
 * caller supplies the request function, so this stays testable and the
 * requests are made from the series page's own tab.
 */

import { jsonRequest, mergeChapters, pagedRequest, pagedWalkDone, planFullList, readFullListReply, readJsonReply } from './full_list';
import type { ListPlan, ListRequest } from './full_list';
import type { SeriesLayout } from './layout';
import type { SeriesChapter } from './read';

/** The body of the reply, or null when the site refused. */
export type ListFetcher = (request: ListRequest) => Promise<string | null>;

export interface FullListResult {
  readonly chapters: readonly SeriesChapter[];
  /** The plan that gave the list; null when none did and only the visible chapters are known. */
  readonly source: ListPlan['kind'] | null;
  /** A page of the list failed or the page limit was hit: chapters may be missing. */
  readonly incomplete: boolean;
}

type PageReader = (page: number) => Promise<SeriesChapter[] | null>;

/** Reads pages from [first] on until one adds nothing. */
async function walk(
  read: PageReader,
  first: number,
  known: readonly SeriesChapter[],
): Promise<{ readonly chapters: SeriesChapter[]; readonly incomplete: boolean }> {
  let chapters = [...known];
  for (let page = first; ; page++) {
    const more = await read(page);
    if (more === null) return { chapters, incomplete: true };
    const before = chapters.length;
    chapters = mergeChapters(chapters, more);
    if (pagedWalkDone(page, before, chapters.length)) return { chapters, incomplete: chapters.length !== before };
  }
}

/** The complete chapter list of the series page [document], starting from what it [shown]. */
export async function fetchFullList(
  document: Document,
  seriesUrl: string,
  layout: SeriesLayout,
  shown: readonly SeriesChapter[],
  fetcher: ListFetcher,
): Promise<FullListResult> {
  const safeFetch = async (request: ListRequest | null): Promise<string | null> => {
    if (request === null) return null;
    try {
      return await fetcher(request);
    } catch {
      return null;
    }
  };
  const readHtml = async (request: ListRequest | null): Promise<SeriesChapter[] | null> => {
    const body = await safeFetch(request);
    const Parser = document.defaultView?.DOMParser;
    if (body === null || Parser === undefined) return null;
    return readFullListReply(new Parser().parseFromString(body, 'text/html'), layout, seriesUrl);
  };

  for (const plan of planFullList(layout, document, seriesUrl)) {
    if (plan.kind === 'visible') {
      if (shown.length > 0) return { chapters: shown, source: 'visible', incomplete: false };
    } else if (plan.kind === 'request') {
      const list = await readHtml(plan.request);
      if (list !== null && list.length > 0) {
        return { chapters: mergeChapters(list, shown), source: 'request', incomplete: false };
      }
    } else if (plan.kind === 'paged') {
      const { chapters, incomplete } = await walk((page) => readHtml(pagedRequest(seriesUrl, plan.param, page)), 2, shown);
      if (chapters.length > 0) return { chapters, source: 'paged', incomplete };
    } else {
      const readJson: PageReader = async (page) => {
        const body = await safeFetch(jsonRequest(plan.spec, seriesUrl, page));
        if (body === null) return null;
        try {
          return readJsonReply(JSON.parse(body), layout, plan.spec, seriesUrl);
        } catch {
          return null;
        }
      };
      const single = plan.paged ? null : await readJson(1);
      const { chapters, incomplete } = plan.paged
        ? await walk(readJson, 1, [])
        : { chapters: single ?? [], incomplete: false };
      if (chapters.length > 0) return { chapters: mergeChapters(chapters, shown), source: 'json', incomplete };
    }
  }
  return { chapters: shown, source: null, incomplete: true };
}
