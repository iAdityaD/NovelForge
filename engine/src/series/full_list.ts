/**
 * The complete chapter list (ENGINE.md §6.2), split the way small reader
 * plugins are: [planFullList] says which request to make (pure, testable
 * without a network), the app makes it from the series page's own tab,
 * and [readFullListReply] parses the reply. Every request stays on the
 * series page's own origin, so a layout can never send anything to
 * another site.
 */

import { readValue, safePattern, type FullListSpec, type SeriesLayout } from './layout';
import { readRows, type SeriesChapter } from './read';

/** Most pages a paged list is walked for. */
export const MAX_LIST_PAGES = 100;

export interface ListRequest {
  readonly url: string;
  readonly method: 'GET' | 'POST';
  /** Form-encoded body for POST. */
  readonly body?: string;
  /** For `paged`: the page number this request asks for. */
  readonly page?: number;
}

export type ListPlan =
  | { readonly kind: 'visible' }
  | { readonly kind: 'request'; readonly request: ListRequest }
  | { readonly kind: 'paged'; readonly param: string; readonly firstPage: ListRequest };

function seriesPathOf(url: URL): string {
  return url.pathname.replace(/\/+$/, '');
}

/** The request one `request` spec makes, or null when it cannot be built here. */
function requestFor(spec: Extract<FullListSpec, { kind: 'request' }>, document: Document, series: URL): ListRequest | null {
  const seriesPath = seriesPathOf(series);
  let path = spec.path.replaceAll('{path}', seriesPath);
  if (spec.from !== undefined) {
    const match = safePattern(spec.from)?.exec(series.pathname);
    if (!match) return null;
    path = path.replace(/\$(\d)/g, (_, index: string) => match[Number(index)] ?? '');
  }
  let body = spec.body;
  if (body !== undefined && body.includes('{id}')) {
    const id = readValue(document, spec.idFrom);
    if (id === null || !/^[\w-]+$/.test(id)) return null;
    body = body.replaceAll('{id}', encodeURIComponent(id));
  }
  let url: URL;
  try {
    url = new URL(path, series.origin);
  } catch {
    return null;
  }
  if (url.origin !== series.origin) return null;
  return { url: url.href, method: spec.method, ...(body !== undefined ? { body } : {}) };
}

/** Page [page] of a paged list. */
export function pagedRequest(seriesUrl: string, param: string, page: number): ListRequest | null {
  try {
    const url = new URL(seriesUrl);
    url.hash = '';
    url.searchParams.set(param, String(page));
    return { url: url.href, method: 'GET', page };
  } catch {
    return null;
  }
}

/**
 * The plans [layout] offers for the series at [seriesUrl], in the order to
 * try them. The app tries the next when one fails or gives no chapters.
 */
export function planFullList(layout: SeriesLayout, document: Document, seriesUrl: string): ListPlan[] {
  let series: URL;
  try {
    series = new URL(seriesUrl);
  } catch {
    return [];
  }
  const plans: ListPlan[] = [];
  for (const spec of layout.fullList) {
    if (spec.kind === 'visible') {
      plans.push({ kind: 'visible' });
    } else if (spec.kind === 'paged') {
      const second = pagedRequest(seriesUrl, spec.param, 2);
      if (second !== null && /^[\w-]{1,20}$/.test(spec.param)) {
        plans.push({ kind: 'paged', param: spec.param, firstPage: second });
      }
    } else {
      const request = requestFor(spec, document, series);
      if (request !== null) plans.push({ kind: 'request', request });
    }
  }
  return plans;
}

/** The chapters in a full-list reply (parsed by the caller into [reply]). */
export function readFullListReply(reply: ParentNode, layout: SeriesLayout, seriesUrl: string): SeriesChapter[] {
  return readRows(reply, layout, seriesUrl, layout.replyRows ?? layout.rows);
}

/**
 * [known] plus the chapters of [more] it does not have yet, by URL. Order:
 * known first, then new ones in the order they came.
 */
export function mergeChapters(known: readonly SeriesChapter[], more: readonly SeriesChapter[]): SeriesChapter[] {
  const seen = new Set(known.map((chapter) => chapter.url));
  const merged = [...known];
  for (const chapter of more) {
    if (seen.has(chapter.url)) continue;
    seen.add(chapter.url);
    merged.push(chapter);
  }
  return merged;
}

/** A paged walk stops when a page adds no new chapter, or at [MAX_LIST_PAGES]. */
export function pagedWalkDone(page: number, before: number, after: number): boolean {
  return after === before || page >= MAX_LIST_PAGES;
}
