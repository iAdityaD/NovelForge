/**
 * The complete chapter list (ENGINE.md §6.2), split the way small reader
 * plugins are: [planFullList] says which request to make (pure, testable
 * without a network), the app makes it from the series page's own tab,
 * and [readFullListReply] parses the reply. Every request stays on the
 * series page's own origin, so a layout can never send anything to
 * another site.
 */

import { parseChapterNumber, parseChapterNumberFromUrl } from '../extract/meta/chapter_number';
import { siteOf, toAbsoluteUrl } from '../util/url';
import { fillSeriesPath, readValue, safePattern, type FullListSpec, type JsonListSpec, type SeriesLayout } from './layout';
import { isOwnChapter, readRows, type SeriesChapter } from './read';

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
  | { readonly kind: 'paged'; readonly param: string; readonly firstPage: ListRequest }
  /** Walk with [jsonRequest] from page 1 when [paged], read each reply with [readJsonReply]. */
  | { readonly kind: 'json'; readonly spec: JsonListSpec; readonly paged: boolean; readonly request: ListRequest };

/** [template] with the series path and the groups of [from] filled in, or null when [from] does not match. */
function fillTemplate(template: string, from: string | undefined, seriesUrl: string): string | null {
  const filled = fillSeriesPath(template, seriesUrl);
  if (filled === null || from === undefined) return filled;
  const match = safePattern(from)?.exec(new URL(seriesUrl).pathname);
  return match ? filled.replace(/\$(\d)/g, (_, index: string) => match[Number(index)] ?? '') : null;
}

/** The request for page [page] of a JSON list, or null when it cannot be built or leaves the site. */
export function jsonRequest(spec: JsonListSpec, seriesUrl: string, page: number): ListRequest | null {
  const path = fillTemplate(spec.path, spec.from, seriesUrl);
  const url = path === null ? null : toAbsoluteUrl(path.replaceAll('{page}', String(page)), seriesUrl);
  if (url === null || new URL(url).origin !== new URL(seriesUrl).origin) return null;
  return { url, method: 'GET', ...(spec.path.includes('{page}') ? { page } : {}) };
}

function field(value: unknown, key: string): unknown {
  return typeof value === 'object' && value !== null && Object.hasOwn(value, key)
    ? (value as Record<string, unknown>)[key]
    : undefined;
}

function textField(item: unknown, key: string): string | null {
  const value = field(item, key);
  return typeof value === 'string' || typeof value === 'number' ? String(value) : null;
}

/** The chapters in a JSON list reply. Items without an address on this site are dropped. */
export function readJsonReply(reply: unknown, layout: SeriesLayout, spec: JsonListSpec, seriesUrl: string): SeriesChapter[] {
  const items = spec.items.split('.').reduce(field, reply);
  const template = fillTemplate(spec.chapterUrl, spec.from, seriesUrl);
  if (!Array.isArray(items) || template === null) return [];
  const chapters = new Map<string, SeriesChapter>();
  for (const item of items as unknown[]) {
    let complete = true;
    const path = template.replace(/\{:(\w+)\}/g, (_, key: string) => {
      const value = textField(item, key);
      if (value === null || value === '') complete = false;
      return value ?? '';
    });
    const url = complete ? toAbsoluteUrl(path, seriesUrl) : null;
    if (url === null || !/^https?:/.test(url) || siteOf(url) !== siteOf(seriesUrl) || chapters.has(url)) continue;
    if (!isOwnChapter(layout, url, seriesUrl)) continue;
    const rawNumber = spec.number === undefined ? null : textField(item, spec.number);
    const number = rawNumber === null || rawNumber.trim() === '' ? Number.NaN : Number(rawNumber);
    const name = (textField(item, spec.label) ?? '').replace(/\s+/g, ' ').trim().slice(0, 200);
    const known = Number.isFinite(number) ? number : (parseChapterNumber(name) ?? parseChapterNumberFromUrl(url));
    chapters.set(url, { url, label: name || (known === null ? '' : `Chapter ${known}`), number: known, locked: false });
  }
  return [...chapters.values()];
}

/** The request one `request` spec makes, or null when it cannot be built here. */
function requestFor(spec: Extract<FullListSpec, { kind: 'request' }>, document: Document, series: URL): ListRequest | null {
  const path = fillTemplate(spec.path, spec.from, series.href);
  if (path === null) return null;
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
    } else if (spec.kind === 'json') {
      const request = jsonRequest(spec, seriesUrl, 1);
      if (request !== null) plans.push({ kind: 'json', spec, paged: request.page !== undefined, request });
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
