/**
 * Series layouts (ENGINE.md §6.2): what a known site layout looks like on
 * a comic's home page, and where the site keeps the comic's complete
 * chapter list. A layout is data (selectors, patterns, templates), never
 * code, so layouts can come from the bank, a learned site or a recipe
 * source. Modelled on how downloaders that reach hundreds of sites work:
 * try each known layout against the page until one fits, instead of
 * guessing from how the page looks.
 */

import { MAX_SELECTOR_LENGTH } from '../rules/site_rule';

/** Longest pattern a layout may carry; longer ones are ignored. */
export const MAX_PATTERN_LENGTH = 200;

/** Reads a value from the first element [selector] matches. */
export interface ValueSource {
  readonly selector: string;
  /** The attribute to read; the element's text when absent. */
  readonly attribute?: string;
}

/**
 * How to reach the series' complete chapter list. Requests are always
 * made to the series page's own site, from its own tab, the same way the
 * site's "show all" button or list script does.
 */
export type FullListSpec =
  /** Everything is on the page already. */
  | { readonly kind: 'visible' }
  /** The list is split over `?param=2, 3...`; walk until a page adds nothing. */
  | { readonly kind: 'paged'; readonly param: string }
  /**
   * One request returns the list. [path] is a template: `{path}` is the
   * series path without its trailing slash, `$1`... are the groups of
   * [from] matched on the series path, `{id}` is [idFrom]'s value.
   */
  | {
      readonly kind: 'request';
      readonly method: 'GET' | 'POST';
      readonly path: string;
      readonly from?: string;
      readonly body?: string;
      readonly idFrom?: readonly ValueSource[];
    }
  | JsonListSpec;

/**
 * The site's own script loads the list as JSON. [path] is a template like
 * the one of `request` (`{path}`, `{slug}`, `$1`...); with `{page}` in it,
 * pages are asked for from 1 until one adds nothing. The rest says where
 * things are in the reply.
 */
export interface JsonListSpec {
  readonly kind: 'json';
  readonly path: string;
  readonly from?: string;
  /** Dotted keys to the array of chapters, like "data.chapters". */
  readonly items: string;
  /** Address of one chapter: the same templates plus `{:key}` for a field of the item. */
  readonly chapterUrl: string;
  /** Field with the chapter's name. */
  readonly label: string;
  /** Field with the chapter's number. */
  readonly number?: string;
}

export interface SeriesLayout {
  /** Short id shown in signals, like "madara". */
  readonly id: string;
  /** The layout only applies when one of these matches. Optional for site-specific layouts. */
  readonly detect?: readonly string[];
  /** Only for these hosts (and their subdomains). */
  readonly hosts?: readonly string[];
  /** A pattern the path of a comic's home page matches; other pages are left alone. */
  readonly homePath?: string;
  /** The series name. */
  readonly title: string;
  /** Elements inside the title to leave out, like a "HOT" badge. */
  readonly titleNoise?: string;
  readonly cover?: string;
  /** One element per chapter row (or the chapter links themselves). */
  readonly rows: string;
  /** The link inside a row; the row itself when it is a link. */
  readonly link?: string;
  /** The label inside a row; the row's text otherwise. */
  readonly label?: string;
  /** Elements inside the label to leave out, like a date. */
  readonly labelNoise?: string;
  /**
   * What the path of this comic's own chapters starts with (`{path}`,
   * `{slug}`), so links to other comics' chapters on the page are dropped.
   */
  readonly chapterPath?: string;
  /** Rows to leave out: [selector] inside the row has text matching [pattern], like "Upcoming". */
  readonly skip?: { readonly selector: string; readonly pattern: string };
  /** An attribute of the row that holds the chapter number, like data-num. */
  readonly numberAttribute?: string;
  /** A pattern on the chapter URL whose first group is the number; a second group is the decimal part. */
  readonly numberPattern?: string;
  /** Matched by a row, or found inside it: the chapter is paid or locked. */
  readonly locked?: string;
  /** On a chapter page: a link back to the series page. */
  readonly seriesLink?: string;
  /** On a chapter page: a pattern on the path whose match (group 1) is the series path. */
  readonly seriesPath?: string;
  /** Rows in a full-list reply when they differ from [rows]. */
  readonly replyRows?: string;
  /** Tried in order; the first that gives chapters wins. */
  readonly fullList: readonly FullListSpec[];
}

/** Fills `{path}` (the series path, no trailing slash) and `{slug}` (its last part) in [template]. */
export function fillSeriesPath(template: string, seriesUrl: string): string | null {
  try {
    const path = new URL(seriesUrl).pathname.replace(/\/+$/, '');
    return template.replaceAll('{path}', path).replaceAll('{slug}', path.slice(path.lastIndexOf('/') + 1));
  } catch {
    return null;
  }
}

/** A selector that is safe to run, or undefined. */
export function safeSelector(selector: string | undefined): string | undefined {
  return selector !== undefined && selector.length > 0 && selector.length <= MAX_SELECTOR_LENGTH
    ? selector
    : undefined;
}

/** A pattern from a layout as a RegExp, or null when absent, too long or invalid. */
export function safePattern(pattern: string | undefined, flags = 'i'): RegExp | null {
  if (pattern === undefined || pattern.length === 0 || pattern.length > MAX_PATTERN_LENGTH) return null;
  try {
    return new RegExp(pattern, flags);
  } catch {
    return null;
  }
}

/** All elements [selector] matches under [root]; none when it is unsafe or invalid. */
export function queryAll(root: ParentNode, selector: string | undefined): Element[] {
  const safe = safeSelector(selector);
  if (safe === undefined) return [];
  try {
    return Array.from(root.querySelectorAll(safe));
  } catch {
    return [];
  }
}

/** The first element [selector] matches under [root], or null. */
export function queryFirst(root: ParentNode, selector: string | undefined): Element | null {
  return queryAll(root, selector)[0] ?? null;
}

/** [element] matches [selector] (false when it is unsafe or invalid). */
export function matchesSelector(element: Element, selector: string | undefined): boolean {
  const safe = safeSelector(selector);
  if (safe === undefined) return false;
  try {
    return element.matches(safe);
  } catch {
    return false;
  }
}

/** The value [sources] point at on [root]: the first non-empty one. */
export function readValue(root: ParentNode, sources: readonly ValueSource[] | undefined): string | null {
  for (const source of sources ?? []) {
    const element = queryFirst(root, source.selector);
    const raw = source.attribute ? element?.getAttribute(source.attribute) : element?.textContent;
    const value = raw?.trim() ?? '';
    if (value !== '' && value.length <= 200) return value;
  }
  return null;
}
