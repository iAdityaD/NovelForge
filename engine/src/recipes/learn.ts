/**
 * Learned recipes (ENGINE.md §7.2): when the heuristics are sure about a
 * page, the engine writes down stable selectors for what it found, so the
 * app can keep them for the host and use them on pages where the
 * heuristics are unsure. Selectors are only kept when they rest on stable
 * ids or class names, never on positions.
 */

import type { PageAnalysis } from '../model';
import { ownParts, robustSelector } from '../picker/selector';
import { MAX_SELECTOR_LENGTH } from '../rules/site_rule';
import { toAbsoluteUrl, withoutHash } from '../util/url';

/** What a page taught: every field is a CSS selector. */
export interface LearnedRecipe {
  readonly pages?: string;
  readonly next?: string;
  readonly prev?: string;
  readonly chapters?: string;
}

/** Below this a chapter page teaches nothing. */
export const LEARN_CONFIDENCE = 0.9;
/** A series page's list is safer to learn (only its links are read). */
export const LEARN_SERIES_CONFIDENCE = 0.8;
/** Fewest chapter links that make a list worth learning. */
const MIN_LIST_CHAPTERS = 3;

function stable(selector: string): string | undefined {
  return selector.length <= MAX_SELECTOR_LENGTH && !selector.includes(':nth-') ? selector : undefined;
}

function hrefOf(anchor: Element, pageUrl: string): string | null {
  const href = toAbsoluteUrl(anchor.getAttribute('href') ?? '', pageUrl);
  return href === null ? null : withoutHash(href);
}

/**
 * A selector whose first match is a link to [url]: themes repeat the
 * next / previous buttons above and below the pages.
 */
function linkSelector(document: Document, url: string, pageUrl: string): string | undefined {
  const target = withoutHash(url);
  const anchor = Array.from(document.querySelectorAll('a[href]')).find((link) => hrefOf(link, pageUrl) === target);
  if (anchor === undefined) return undefined;
  for (const part of ownParts(anchor)) {
    try {
      const first = document.querySelector(part);
      if (first !== null && hrefOf(first, pageUrl) === target) return stable(part);
    } catch {
      // An odd class name; try the next one.
    }
  }
  return undefined;
}

/** The deepest element that holds every one of [elements]. */
function commonAncestor(elements: readonly Element[]): Element | null {
  let ancestor: Element | null = elements[0] ?? null;
  while (ancestor !== null && !elements.every((element) => ancestor?.contains(element))) {
    ancestor = ancestor.parentElement;
  }
  return ancestor;
}

/** A recipe for the page's host from a confident [analysis], or null. */
export function learnRecipe(document: Document, analysis: PageAnalysis): LearnedRecipe | null {
  const confidence = analysis.confidence[analysis.kind];
  const needed = analysis.kind === 'title_details' ? LEARN_SERIES_CONFIDENCE : LEARN_CONFIDENCE;
  if (confidence < needed) return null;
  const pageUrl = analysis.url;
  let learned: LearnedRecipe = {};

  const extraction = analysis.extraction;
  if (analysis.kind === 'chapter_images' && extraction !== undefined) {
    const sure = extraction.pages.filter((page) => !page.uncertain).length;
    const container = extraction.containerSelector ? safeQuery(document, extraction.containerSelector) : null;
    const pages = sure >= 2 && container !== null ? stable(robustSelector(container)) : undefined;
    const next = extraction.nav.next ? linkSelector(document, extraction.nav.next.url, pageUrl) : undefined;
    const prev = extraction.nav.prev ? linkSelector(document, extraction.nav.prev.url, pageUrl) : undefined;
    learned = { ...(pages ? { pages } : {}), ...(next ? { next } : {}), ...(prev ? { prev } : {}) };
  }

  const chapters = analysis.title?.chapters ?? [];
  if (analysis.kind === 'title_details' && chapters.length >= MIN_LIST_CHAPTERS) {
    const urls = new Set(chapters.map((chapter) => withoutHash(chapter.url)));
    const anchors = Array.from(document.querySelectorAll('a[href]')).filter((anchor) => {
      const href = hrefOf(anchor, pageUrl);
      return href !== null && urls.has(href);
    });
    const list = commonAncestor(anchors);
    const tag = list?.tagName.toLowerCase();
    const selector = list && tag !== 'body' && tag !== 'html' && tag !== 'main' ? stable(robustSelector(list)) : undefined;
    if (selector) learned = { ...learned, chapters: selector };
  }

  return Object.keys(learned).length > 0 ? learned : null;
}

function safeQuery(document: Document, selector: string): Element | null {
  try {
    return document.querySelector(selector);
  } catch {
    return null;
  }
}

/** A learned recipe from the app, checked field by field, or null. */
export function parseLearnedRecipe(value: unknown): LearnedRecipe | null {
  if (typeof value !== 'object' || value === null) return null;
  const record = value as Record<string, unknown>;
  const field = (name: keyof LearnedRecipe): string | undefined => {
    const selector = record[name];
    return typeof selector === 'string' && selector.trim() !== '' && selector.length <= MAX_SELECTOR_LENGTH
      ? selector
      : undefined;
  };
  const pages = field('pages');
  const next = field('next');
  const prev = field('prev');
  const chapters = field('chapters');
  const recipe: LearnedRecipe = {
    ...(pages ? { pages } : {}),
    ...(next ? { next } : {}),
    ...(prev ? { prev } : {}),
    ...(chapters ? { chapters } : {}),
  };
  return Object.keys(recipe).length > 0 ? recipe : null;
}
