/** Minimal text-chapter extraction by text density (ENGINE.md 5). */

import type { TextExtraction } from '../../model';
import { looksLikeChromeSignature } from '../images/signals';
import { signatureOf } from '../../dom/elements';
import { toAbsoluteUrl } from '../../util/url';

const ALLOWED = new Set(['P', 'H1', 'H2', 'H3', 'H4', 'EM', 'STRONG', 'BR', 'IMG', 'BLOCKQUOTE', 'HR']);
const SKIPPED = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'IFRAME', 'FORM', 'INPUT', 'TEXTAREA', 'SELECT', 'BUTTON', 'NAV', 'svg']);

export interface TextBlockStats {
  readonly textLength: number;
  readonly paragraphCount: number;
  readonly linkDensity: number;
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function linkTextLength(element: Element): number {
  let total = 0;
  element.querySelectorAll('a').forEach((anchor) => {
    total += (anchor.textContent ?? '').trim().length;
  });
  return total;
}

/** Text length, paragraph count and link density of an element. */
export function statsOf(element: Element): TextBlockStats {
  const textLength = (element.textContent ?? '').replace(/\s+/g, ' ').trim().length;
  const paragraphs = Array.from(element.querySelectorAll('p')).filter(
    (paragraph) => (paragraph.textContent ?? '').trim().length >= 40,
  ).length;
  return {
    textLength,
    paragraphCount: paragraphs,
    linkDensity: textLength === 0 ? 0 : linkTextLength(element) / textLength,
  };
}

/** The element whose direct paragraphs hold the most text, outside page chrome. */
export function findMainTextBlock(document: Document): Element | null {
  const scores = new Map<Element, number>();
  document.querySelectorAll('p, br').forEach((node) => {
    const parent = node.parentElement;
    if (!parent) return;
    const text = node.tagName === 'BR' ? (node.previousSibling?.textContent ?? '') : (node.textContent ?? '');
    const length = text.trim().length;
    if (length < 25) return;
    scores.set(parent, (scores.get(parent) ?? 0) + length);
  });
  let best: Element | null = null;
  let bestScore = 0;
  for (const [element, rawScore] of scores) {
    let penalty = 1;
    for (let current: Element | null = element; current && current.tagName !== 'BODY'; current = current.parentElement) {
      if (looksLikeChromeSignature(signatureOf(current))) {
        penalty = 0.2;
        break;
      }
    }
    const stats = statsOf(element);
    const score = rawScore * penalty * (1 - Math.min(stats.linkDensity, 0.9));
    if (score > bestScore) {
      best = element;
      bestScore = score;
    }
  }
  return bestScore >= 500 ? best : null;
}

function sanitize(node: Node, base: string): string {
  if (node.nodeType === 3) return escapeHtml(node.textContent ?? '');
  if (node.nodeType !== 1) return '';
  const element = node as Element;
  if (SKIPPED.has(element.tagName) || element.tagName.toLowerCase() === 'svg') return '';
  const inner = Array.from(element.childNodes).map((child) => sanitize(child, base)).join('');
  if (!ALLOWED.has(element.tagName)) return inner;
  const tag = element.tagName.toLowerCase();
  if (tag === 'br' || tag === 'hr') return `<${tag}>`;
  if (tag === 'img') {
    const src = toAbsoluteUrl(element.getAttribute('src') ?? '', base);
    return src && /^https?:/.test(src) ? `<img src="${escapeHtml(src)}">` : '';
  }
  return inner.trim() === '' ? '' : `<${tag}>${inner}</${tag}>`;
}

export function extractText(document: Document): TextExtraction | null {
  const block = findMainTextBlock(document);
  if (block === null) return null;
  const html = sanitize(block, document.baseURI).replace(/\s+/g, ' ').trim();
  return { html, paragraphCount: statsOf(block).paragraphCount };
}
