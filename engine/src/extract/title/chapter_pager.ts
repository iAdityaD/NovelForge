/**
 * Chapter lists split over pages by buttons that load the next page in
 * place ("1 2 3", no page URLs): the app asks the engine to press each
 * number and collect every chapter (ENGINE.md 4.1, protocol v6). When the
 * pages have their own URLs, `listPages` covers it instead.
 */

import { hostOf, toAbsoluteUrl, withoutHash } from '../../util/url';

/** Most list pages pressed through on one series. */
export const MAX_PAGER_PAGES = 100;

export interface ChapterPager {
  /** Highest page number visible. */
  readonly count: number;
  /** The page shown now (1-based). */
  readonly current: number;
}

const CLICKABLE = 'a, button, [role="button"], [role="link"], li, span, div';
/** Sidebars and site chrome list other things (rankings, menus). */
const SIDE_AREA = 'aside, header, footer, [role="menu"], [role="tablist"], .sidebar, .menu, .navbar';
const ACTIVE = /\b(active|current|selected|is-active|on)\b/i;

/** "3" → 3; anything else (words, "Next", "»") → null. */
export function pagerNumberOf(text: string): number | null {
  const trimmed = text.replace(/\s+/g, '').trim();
  if (!/^\d{1,3}$/.test(trimmed)) return null;
  const value = Number(trimmed);
  return value >= 1 && value <= MAX_PAGER_PAGES ? value : null;
}

/**
 * Whether [element] goes to its own page (then it is not a button that
 * loads the list in place).
 */
function hasOwnUrl(element: Element, pageUrl: string): boolean {
  const anchor = element.closest('a[href]');
  if (!anchor) return false;
  const raw = anchor.getAttribute('href') ?? '';
  if (raw === '' || raw.startsWith('#') || /^javascript:/i.test(raw)) return false;
  const href = toAbsoluteUrl(raw, pageUrl);
  return href !== null && hostOf(href) === hostOf(pageUrl) && withoutHash(href) !== withoutHash(pageUrl);
}

/** The innermost element whose own text is the number (not its wrapper). */
function numberedElements(root: ParentNode): { element: Element; n: number }[] {
  const found: { element: Element; n: number }[] = [];
  root.querySelectorAll(CLICKABLE).forEach((element) => {
    const n = pagerNumberOf(element.textContent ?? '');
    if (n === null) return;
    // Keep the innermost of nested matches (li > a > span "2").
    const inner = [...element.querySelectorAll(CLICKABLE)].some(
      (child) => pagerNumberOf(child.textContent ?? '') === n,
    );
    if (!inner) found.push({ element, n });
  });
  return found;
}

function isActive(element: Element): boolean {
  for (let node: Element | null = element; node && node !== element.parentElement?.parentElement; node = node.parentElement) {
    if (node.getAttribute('aria-current') !== null && node.getAttribute('aria-current') !== 'false') return true;
    if (node.getAttribute('aria-selected') === 'true') return true;
    if (ACTIVE.test(node.getAttribute('class') ?? '')) return true;
    if (node.hasAttribute('disabled')) return true;
  }
  return false;
}

/** Levels from [element] up to [ancestor], or Infinity. */
function depthBelow(element: Element, ancestor: Element): number {
  let depth = 0;
  for (let node: Element | null = element; node; node = node.parentElement) {
    if (node === ancestor) return depth;
    depth++;
  }
  return Number.POSITIVE_INFINITY;
}

/** Smallest element containing every chapter link. */
function chapterArea(anchors: readonly Element[]): Element | null {
  if (anchors.length === 0) return null;
  let area: Element | null = anchors[0]?.parentElement ?? null;
  while (area && !anchors.every((anchor) => area?.contains(anchor))) area = area.parentElement;
  return area;
}

/**
 * The pager under (or next to) the chapter list, or null. It needs two or
 * more numbered buttons in one group, starting at 1 or 2, near the list,
 * without their own page URLs.
 */
export function findChapterPager(
  document: Document,
  pageUrl: string,
  chapterUrls: ReadonlySet<string>,
  options: { anyStart?: boolean } = {},
): { pager: ChapterPager; buttons: Map<number, Element> } | null {
  if (chapterUrls.size === 0) return null;
  const anchors: Element[] = [];
  document.querySelectorAll('a[href]').forEach((anchor) => {
    const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
    if (href && chapterUrls.has(withoutHash(href))) anchors.push(anchor);
  });
  const area = chapterArea(anchors);
  if (!area) return null;

  const groups = new Map<Element, { element: Element; n: number }[]>();
  for (const entry of numberedElements(document)) {
    if (hasOwnUrl(entry.element, pageUrl)) continue;
    // Chapter links themselves can be bare numbers; never press those.
    if (anchors.some((anchor) => anchor.contains(entry.element) || entry.element.contains(anchor))) continue;
    // Group by the parent of the button's list item.
    const item = entry.element.closest('li') ?? entry.element;
    const parent = item.parentElement;
    if (!parent) continue;
    const list = groups.get(parent) ?? [];
    list.push(entry);
    groups.set(parent, list);
  }

  let best: { buttons: Map<number, Element>; current: number } | null = null;
  for (const [parent, entries] of groups) {
    const buttons = new Map<number, Element>();
    for (const { element, n } of entries) if (!buttons.has(n)) buttons.set(n, element);
    const numbers = [...buttons.keys()].sort((a, b) => a - b);
    // A first look needs 1 or 2; while pressing through, the buttons can
    // slide (1–5, then 3–7) and any window counts.
    if (numbers.length < 2 || (!options.anyStart && (numbers[0] ?? 99) > 2)) continue;
    // Near the list: inside the list's area, or a sibling of it a few
    // levels up (a footer under the list).
    if (parent.closest(SIDE_AREA)) continue;
    let common: Element | null = area;
    let levels = 0;
    while (common && !common.contains(parent) && levels < 3) {
      common = common.parentElement;
      levels++;
    }
    if (!common?.contains(parent) || depthBelow(parent, common) > 4) continue;
    let current = 0;
    for (const [n, element] of buttons) if (isActive(element)) current = n;
    // The current page is often plain text, not a button: the gap.
    if (current === 0) {
      const max = numbers[numbers.length - 1] ?? 0;
      for (let n = numbers[0] ?? 1; n <= max; n++) if (!buttons.has(n)) current = n;
    }
    if (current === 0) current = numbers[0] ?? 1;
    if (best === null || buttons.size > best.buttons.size) best = { buttons, current };
  }
  if (best === null) return null;
  const count = Math.max(best.current, ...best.buttons.keys());
  return { pager: { count, current: best.current }, buttons: best.buttons };
}
