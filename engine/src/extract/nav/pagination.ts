/**
 * Finds the other pages of a page that is split in parts: a chapter shown
 * a few images per page, or a series whose chapter list has pages
 * (ENGINE.md 4.1). Works on link facts so it is testable without a DOM.
 */

import { withoutHash } from '../../util/url';
import { parseChapterNumberFromUrl } from '../meta/chapter_number';

export interface PageLink {
  readonly url: string;
  /** Visible text of the link or option, normalised. */
  readonly text: string;
}

export interface Pagination {
  /** 1-based number of the page the analysis ran on. */
  readonly current: number;
  /** Every page in order; urls[0] is page 1. */
  readonly urls: readonly string[];
}

/** "2", "Page 2", "p. 2", "2/60", "2 of 60", "- 2 -" → 2. */
export function pageNumberOfText(text: string): number | null {
  const match = /^[\s\-–—[(]*(?:page|pg|p\.?|seite|página|pagina|페이지)?\s*(\d{1,4})\s*(?:(?:\/|of|de|von)\s*\d{1,4})?[\s\-–—\])]*$/i.exec(
    text,
  );
  if (!match?.[1]) return null;
  const value = Number(match[1]);
  return value >= 1 ? value : null;
}

/** "1/60", "Page 3 of 60" → 60. */
export function totalOfText(text: string): number | null {
  const match = /\d{1,4}\s*(?:\/|of|de|von)\s*(\d{1,4})\s*$/i.exec(text.trim());
  return match?.[1] ? Number(match[1]) : null;
}

const TEMPLATE_MARK = '\u0000';

/** Templates that turn [n] back into [url]: each digit run equal to n. */
function templatesOf(url: string, n: number): string[] {
  const templates: string[] = [];
  const digits = String(n);
  const pattern = /\d+/g;
  let match: RegExpExecArray | null;
  while ((match = pattern.exec(url)) !== null) {
    if (match[0] === digits) {
      templates.push(url.slice(0, match.index) + TEMPLATE_MARK + url.slice(match.index + match[0].length));
    }
  }
  return templates;
}

function fill(template: string, n: number): string {
  return template.replace(TEMPLATE_MARK, String(n));
}

function pathOf(url: string): string {
  try {
    const parsed = new URL(url);
    return parsed.origin + parsed.pathname.replace(/\/$/, '');
  } catch {
    return '';
  }
}

/**
 * Whether a page-number pattern belongs to [pagePath]: `?page=N` on the
 * same path, or a numbered last segment under the same parent.
 */
function staysOnPath(template: string, pagePath: string): boolean {
  const sample = pathOf(fill(template, 987));
  if (sample === '') return false;
  if (sample === pagePath) return true;
  const slash = sample.lastIndexOf('/');
  if (!sample.slice(slash).includes('987')) return false;
  const parent = sample.slice(0, slash);
  return parent.length > 0 && (pagePath === parent || pagePath.startsWith(`${parent}/`));
}

export interface PaginationOptions {
  /** Most pages to return. */
  readonly maxPages: number;
  /**
   * For chapters: reject templates whose number is the chapter number in
   * the URL (that is the chapter list, not the chapter's pages).
   */
  readonly rejectChapterNumbers: boolean;
}

/**
 * The pagination of [pageUrl] from the page's numbered links, or
 * undefined. A pagination needs two numbered links that share one URL
 * pattern on this page's own path.
 */
export function findPagination(
  links: readonly PageLink[],
  pageUrl: string,
  options: PaginationOptions,
): Pagination | undefined {
  const page = withoutHash(pageUrl);
  const pagePath = pathOf(page);
  if (pagePath === '') return undefined;

  const numbered: { url: string; n: number }[] = [];
  let total = 0;
  for (const link of links) {
    const n = pageNumberOfText(link.text);
    if (n === null) continue;
    total = Math.max(total, totalOfText(link.text) ?? 0);
    numbered.push({ url: withoutHash(link.url), n });
  }
  if (numbered.length < 2) return undefined;

  // The pattern most numbered links agree on.
  const support = new Map<string, Map<number, string>>();
  for (const { url, n } of numbered) {
    for (const template of templatesOf(url, n)) {
      // Only pages of this page: the pattern must stay on its path.
      if (!staysOnPath(template, pagePath)) continue;
      const pages = support.get(template) ?? new Map<number, string>();
      pages.set(n, url);
      support.set(template, pages);
    }
  }
  let best: { template: string; pages: Map<number, string> } | undefined;
  for (const [template, pages] of support) {
    if (pages.size < 2) continue;
    if (best === undefined || pages.size > best.pages.size) best = { template, pages };
  }
  if (best === undefined) return undefined;
  const { template, pages } = best;

  if (options.rejectChapterNumbers) {
    const varying = [...pages.keys()].filter((n) => parseChapterNumberFromUrl(fill(template, n)) === n);
    if (varying.length >= 2) return undefined;
  }

  let current = 1;
  for (const n of pages.keys()) {
    if (fill(template, n) === page) current = n;
  }
  if (current === 1) {
    // Is this page a numbered one the links do not include?
    for (let n = 2; n <= 999; n++) {
      if (fill(template, n) === page) {
        current = n;
        break;
      }
      if (n > Math.max(...pages.keys()) + 1) break;
    }
  }
  const highest = Math.max(current, total, ...pages.keys());
  const count = Math.min(highest, options.maxPages);
  if (count < 2) return undefined;

  const urls: string[] = [];
  for (let n = 1; n <= count; n++) {
    if (n === current) urls.push(page);
    else if (pages.has(n)) urls.push(pages.get(n) ?? '');
    else urls.push(fill(template, n));
  }
  return { current, urls };
}
