/**
 * Site rules (ENGINE.md §7): selectors the user picked with "Fix this
 * page". Tried before heuristics; a rule that no longer matches is
 * reported stale and heuristics run as usual.
 */

/** Longest selector the engine accepts from the app. */
export const MAX_SELECTOR_LENGTH = 512;

export interface SiteRule {
  /** The element that holds the chapter's pages. */
  readonly content?: string;
  /** The next / previous chapter link or button. */
  readonly next?: string;
  readonly prev?: string;
}

function selectorOf(value: unknown): string | undefined {
  return typeof value === 'string' && value.trim() !== '' && value.length <= MAX_SELECTOR_LENGTH
    ? value
    : undefined;
}

/** A rule from the app, or null when it has nothing usable. */
export function parseSiteRule(value: unknown): SiteRule | null {
  if (typeof value !== 'object' || value === null) return null;
  const record = value as Record<string, unknown>;
  const content = selectorOf(record['content']);
  const next = selectorOf(record['next']);
  const prev = selectorOf(record['prev']);
  if (content === undefined && next === undefined && prev === undefined) return null;
  return {
    ...(content !== undefined ? { content } : {}),
    ...(next !== undefined ? { next } : {}),
    ...(prev !== undefined ? { prev } : {}),
  };
}

/** The one element [selector] matches, or null (none, several, or invalid). */
export function matchOne(document: Document, selector: string | undefined): Element | null {
  if (selector === undefined) return null;
  try {
    const found = document.querySelectorAll(selector);
    return found.length === 1 ? (found[0] ?? null) : null;
  } catch {
    return null;
  }
}
