/** Finds next / previous / chapter-list links (ENGINE.md 4). */

import type { ChapterNavigation, NavLink } from '../../model';
import { signatureOf } from '../../dom/elements';
import { toAbsoluteUrl, withoutHash } from '../../util/url';
import { parseChapterNumberFromUrl, parseChapterNumber } from '../meta/chapter_number';
import { CHAPTER_LIST_PATTERN, NEXT_ARROWS, NEXT_WORDS, PREV_ARROWS, PREV_WORDS } from './lexicon';
import type { PageLink } from './pagination';

export interface LinkFacts {
  readonly url: string;
  /** Visible text, aria-label and title, normalised. */
  readonly text: string;
  readonly rel: string;
  /** id + classes of the link and its parent. */
  readonly signature: string;
}

export type Direction = 'next' | 'prev';

function normalise(text: string): string {
  return text.replace(/\s+/g, ' ').trim().toLowerCase();
}

function stripArrows(text: string): string {
  return text.replace(/[›»→⟩▶❯⇨‹«←⟨◀❮⇦<>]+/g, ' ').replace(/\s+/g, ' ').trim();
}

function textScore(text: string, words: readonly string[], arrows: readonly string[]): number {
  const plain = stripArrows(text);
  if (words.includes(plain)) return 4;
  if (words.some((word) => plain.startsWith(`${word} `) || plain.endsWith(` ${word}`))) return 3;
  if (plain.length <= 30 && words.some((word) => word.length > 2 && plain.includes(word))) return 2;
  if (plain === '' && arrows.some((arrow) => text.includes(arrow))) return 1.5;
  return 0;
}

/** Skeleton of a path with numbers replaced, to compare chapter URLs. */
export function pathSkeleton(url: string): string {
  try {
    const parsed = new URL(url);
    return parsed.hostname + parsed.pathname.replace(/\d+(?:[.-]\d+)?/g, '#').replace(/\/$/, '');
  } catch {
    return '';
  }
}

/** Pure score of one link as next or previous chapter. */
export function scoreNavLink(link: LinkFacts, direction: Direction, pageUrl: string): number {
  const words = direction === 'next' ? NEXT_WORDS : PREV_WORDS;
  const arrows = direction === 'next' ? NEXT_ARROWS : PREV_ARROWS;
  let score = textScore(link.text, words, arrows);
  if (link.rel.split(/\s+/).includes(direction)) score += 4;
  if (direction === 'next' ? /(?:^|[\s_-])next/.test(link.signature) : /(?:^|[\s_-])prev/.test(link.signature)) {
    score += 2;
  }
  const current = parseChapterNumberFromUrl(pageUrl);
  const target = parseChapterNumberFromUrl(link.url);
  if (current !== null && target !== null && pathSkeleton(link.url) === pathSkeleton(pageUrl)) {
    const step = target - current;
    const forward = step > 0 && step <= 1;
    const backward = step < 0 && step >= -1;
    if ((direction === 'next' && forward) || (direction === 'prev' && backward)) score += 3;
    if ((direction === 'next' && step < 0) || (direction === 'prev' && step > 0)) score -= 4;
  }
  return score;
}

function collectLinks(document: Document, base: string): LinkFacts[] {
  const links: LinkFacts[] = [];
  document.querySelectorAll('a[href], link[rel][href]').forEach((element) => {
    const href = element.getAttribute('href') ?? '';
    if (href.startsWith('#') || /^\s*javascript:/i.test(href)) return;
    const url = toAbsoluteUrl(href, base);
    if (url === null) return;
    const text = normalise(
      [element.textContent ?? '', element.getAttribute('aria-label') ?? '', element.getAttribute('title') ?? '']
        .filter((part) => part.trim() !== '')
        .join(' '),
    );
    const parent = element.parentElement;
    links.push({
      url,
      text,
      rel: (element.getAttribute('rel') ?? '').toLowerCase(),
      signature: `${signatureOf(element)} ${parent ? signatureOf(parent) : ''}`,
    });
  });
  return links;
}

/** Chapter `<select>` options that are URLs, as extra link candidates. */
function selectOptionLinks(document: Document, base: string): LinkFacts[] {
  const links: LinkFacts[] = [];
  document.querySelectorAll('select option').forEach((option) => {
    const value = option.getAttribute('value') ?? '';
    const label = option.textContent ?? '';
    if (!/\/|https?:/.test(value) || parseChapterNumber(label) === null) return;
    const url = toAbsoluteUrl(value, base);
    if (url) links.push({ url, text: '', rel: '', signature: 'option' });
  });
  return links;
}

function pickBest(
  links: readonly LinkFacts[],
  direction: Direction,
  pageUrl: string,
): NavLink | undefined {
  const self = withoutHash(pageUrl);
  const byUrl = new Map<string, { score: number; count: number }>();
  for (const link of links) {
    if (withoutHash(link.url) === self) continue;
    const score = scoreNavLink(link, direction, pageUrl);
    if (score <= 0) continue;
    const entry = byUrl.get(link.url);
    if (entry) {
      entry.score = Math.max(entry.score, score);
      entry.count++;
    } else {
      byUrl.set(link.url, { score, count: 1 });
    }
  }
  let best: NavLink | undefined;
  let bestScore = 0;
  for (const [url, { score, count }] of byUrl) {
    const total = score + (count > 1 ? 1 : 0);
    if (total >= 3 && total > bestScore) {
      bestScore = total;
      best = { url, confidence: Math.min(1, Math.round((total / 8) * 100) / 100) };
    }
  }
  return best;
}

function findChapterList(links: readonly LinkFacts[], pageUrl: string, exclude: readonly string[]): NavLink | undefined {
  let parentPath = '';
  try {
    const parsed = new URL(pageUrl);
    parentPath = new URL(parsed.pathname.replace(/\/[^/]+\/?$/, '/'), parsed.origin).href;
  } catch {
    // keep empty
  }
  let best: NavLink | undefined;
  for (const link of links) {
    if (exclude.includes(link.url) || withoutHash(link.url) === withoutHash(pageUrl)) continue;
    let score = 0;
    if (CHAPTER_LIST_PATTERN.test(link.text)) score += 3;
    if (link.url === parentPath || `${link.url}/` === parentPath) score += 2;
    if (/(?:^|[\s_-])(?:chapter-?list|chapters|all-?chapters|index)(?:$|[\s_-])/.test(link.signature)) score += 2;
    if (score >= 3 && (best === undefined || score / 6 > best.confidence)) {
      best = { url: link.url, confidence: Math.min(1, Math.round((score / 6) * 100) / 100) };
    }
  }
  return best;
}

/**
 * Links and `<select>` options with their text, for page-number detection.
 * Options whose value is not a URL are left out.
 */
export function collectPageLinks(document: Document, base: string): PageLink[] {
  const links: PageLink[] = [];
  document.querySelectorAll('a[href]').forEach((element) => {
    const href = element.getAttribute('href') ?? '';
    if (href.startsWith('#') || /^\s*javascript:/i.test(href)) return;
    const url = toAbsoluteUrl(href, base);
    if (url !== null) links.push({ url, text: normalise(element.textContent ?? '') });
  });
  document.querySelectorAll('select option').forEach((option) => {
    const value = option.getAttribute('value') ?? '';
    if (!/\/|https?:|^\?/.test(value)) return;
    const url = toAbsoluteUrl(value, base);
    if (url !== null) links.push({ url, text: normalise(option.textContent ?? '') });
  });
  return links;
}

const BUTTON_SELECTOR =
  'button, [role="button"], a[href^="#"], a[href^="javascript:"], a:not([href]), [onclick]';

/** Pure score of a control without a URL (a button) as next or previous. */
export function scoreNavButton(text: string, signature: string, direction: Direction): number {
  const words = direction === 'next' ? NEXT_WORDS : PREV_WORDS;
  const arrows = direction === 'next' ? NEXT_ARROWS : PREV_ARROWS;
  let score = textScore(text, words, arrows);
  if (direction === 'next' ? /(?:^|[\s_-])next/.test(signature) : /(?:^|[\s_-])prev/.test(signature)) {
    score += 2;
  }
  // "Next page" is page navigation, not the next chapter.
  if (/\bpage\b/.test(text)) score -= 3;
  return score;
}

/**
 * The page's own next / previous chapter control when it has no link (a
 * button run by the site's script), or null. Used to press it for the
 * user from the reader.
 */
export function findNavButton(document: Document, direction: Direction): HTMLElement | null {
  let best: HTMLElement | null = null;
  let bestScore = 0;
  document.querySelectorAll(BUTTON_SELECTOR).forEach((element) => {
    if (!(element instanceof HTMLElement)) return;
    if (element.hasAttribute('disabled') || element.getAttribute('aria-disabled') === 'true') return;
    if (/(?:^|[\s_-])disabled(?:$|[\s_-])/.test(element.className.toString())) return;
    const text = normalise(
      [element.textContent ?? '', element.getAttribute('aria-label') ?? '', element.getAttribute('title') ?? '']
        .filter((part) => part.trim() !== '')
        .join(' '),
    );
    if (text.length > 40) return;
    const parent = element.parentElement;
    const signature = `${signatureOf(element)} ${parent ? signatureOf(parent) : ''}`;
    const score = scoreNavButton(text, signature, direction);
    if (score >= 3 && score > bestScore) {
      bestScore = score;
      best = element;
    }
  });
  return best;
}

export function findNavigation(document: Document, pageUrl: string): ChapterNavigation {
  const base = document.baseURI || pageUrl;
  const links = [...collectLinks(document, base), ...selectOptionLinks(document, base)];
  const next = pickBest(links, 'next', pageUrl);
  const prev = pickBest(links, 'prev', pageUrl);
  const exclude = [next?.url, prev?.url].filter((url): url is string => url !== undefined);
  const chapterList = findChapterList(links, pageUrl, exclude);
  const nextClick = next === undefined && findNavButton(document, 'next') !== null;
  const prevClick = prev === undefined && findNavButton(document, 'prev') !== null;
  return {
    ...(next ? { next } : {}),
    ...(prev && prev.url !== next?.url ? { prev } : {}),
    ...(chapterList ? { chapterList } : {}),
    ...(nextClick ? { nextClick: true } : {}),
    ...(prevClick ? { prevClick: true } : {}),
  };
}
