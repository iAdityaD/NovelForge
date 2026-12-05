/** Collects image candidates from the live DOM (ENGINE.md 3.1). */

import { resolveImageSource } from '../extract/images/resolve';
import { looksLikeAdSignature, looksLikeChromeSignature } from '../extract/images/signals';
import { toAbsoluteUrl } from '../util/url';
import { ancestorsOf, attributesOf, signatureOf } from './elements';

export type CandidateKind = 'img' | 'background' | 'canvas';

export interface ImageCandidate {
  readonly element: Element;
  /** Position in document order. */
  readonly order: number;
  readonly kind: CandidateKind;
  /** Absolute URL, or null while only a placeholder is known. */
  readonly url: string | null;
  /** Best known display width/height in CSS px (0 = unknown). */
  readonly width: number;
  readonly height: number;
  readonly naturalWidth: number;
  /** Width from layout (0 where there is no layout, e.g. in tests). */
  readonly renderedWidth: number;
  readonly alt: string;
  /** Closest link around the image. */
  readonly linkHref: string | null;
  /** Page number written on the element (data-page, alt "Page 12"). */
  readonly explicitPage: number | null;
  readonly inAdContainer: boolean;
  readonly inPageChrome: boolean;
}

function numberAttribute(element: Element, name: string): number {
  const value = Number.parseFloat(element.getAttribute(name) ?? '');
  return Number.isFinite(value) && value > 0 ? value : 0;
}

function stylePixels(element: Element, property: 'width' | 'height'): number {
  const style = (element as HTMLElement).style as CSSStyleDeclaration | undefined;
  const value = style?.getPropertyValue(property) ?? '';
  const match = /^(\d+(?:\.\d+)?)px$/.exec(value.trim());
  return match ? Number(match[1]) : 0;
}

function measure(element: Element): {
  width: number;
  height: number;
  naturalWidth: number;
  renderedWidth: number;
} {
  const image = element as HTMLImageElement;
  const naturalWidth = typeof image.naturalWidth === 'number' ? image.naturalWidth : 0;
  const naturalHeight = typeof image.naturalHeight === 'number' ? image.naturalHeight : 0;
  const rect = element.getBoundingClientRect();
  const width =
    rect.width || numberAttribute(element, 'width') || stylePixels(element, 'width') || naturalWidth;
  const height =
    rect.height || numberAttribute(element, 'height') || stylePixels(element, 'height') || naturalHeight;
  return { width, height, naturalWidth, renderedWidth: rect.width };
}

function explicitPageOf(element: Element): number | null {
  for (const name of ['data-page', 'data-index', 'data-page-number', 'data-p']) {
    const value = element.getAttribute(name) ?? element.parentElement?.getAttribute(name);
    if (value && /^\d+$/.test(value.trim())) return Number(value);
  }
  const alt = element.getAttribute('alt') ?? '';
  const match = /\b(?:page|p\.?|pg)\s*(\d+)\b/i.exec(alt);
  return match ? Number(match[1]) : null;
}

function contextOf(element: Element): { inAdContainer: boolean; inPageChrome: boolean } {
  let inAdContainer = looksLikeAdSignature(signatureOf(element));
  let inPageChrome = false;
  for (const ancestor of ancestorsOf(element)) {
    if (ancestor.tagName === 'BODY') break;
    const signature = signatureOf(ancestor);
    if (!inAdContainer && (ancestor.tagName === 'INS' || looksLikeAdSignature(signature))) {
      inAdContainer = true;
    }
    if (!inPageChrome && looksLikeChromeSignature(signature)) inPageChrome = true;
  }
  return { inAdContainer, inPageChrome };
}

function linkOf(element: Element, base: string): string | null {
  const anchor = element.closest('a[href]');
  const href = anchor?.getAttribute('href');
  return href ? toAbsoluteUrl(href, base) : null;
}

function imageSource(image: HTMLImageElement): { url: string | null; pending: boolean } {
  const attributes = attributesOf(image);
  const picture = image.parentElement?.tagName === 'PICTURE' ? image.parentElement : null;
  if (picture && !attributes.has('srcset')) {
    const source = picture.querySelector('source[srcset]');
    const srcset = source?.getAttribute('srcset');
    if (srcset) attributes.set('srcset', srcset);
  }
  return resolveImageSource(attributes, image.currentSrc || '');
}

const BACKGROUND_URL = /url\(\s*(['"]?)(.*?)\1\s*\)/i;

/** All img, background-image and canvas candidates in document order. */
export function collectImageCandidates(document: Document): ImageCandidate[] {
  const base = document.baseURI;
  const candidates: ImageCandidate[] = [];
  const elements = document.querySelectorAll('img, canvas, [style*="background"]');
  // With layout (a real browser), elements that render no box at all are
  // hidden (display: none), e.g. the reader a single-page site keeps after
  // going back to the series page. Without layout (tests) nothing is hidden.
  const hasLayout = (document.documentElement?.getBoundingClientRect().height ?? 0) > 0;
  elements.forEach((element) => {
    if (hasLayout && element.getClientRects().length === 0) return;
    const order = candidates.length;
    const { width, height, naturalWidth, renderedWidth } = measure(element);
    const { inAdContainer, inPageChrome } = contextOf(element);
    const common = {
      element,
      order,
      width,
      height,
      naturalWidth,
      renderedWidth,
      alt: element.getAttribute('alt') ?? '',
      linkHref: linkOf(element, base),
      explicitPage: explicitPageOf(element),
      inAdContainer,
      inPageChrome,
    };
    if (element.tagName === 'IMG') {
      const { url } = imageSource(element as HTMLImageElement);
      candidates.push({ ...common, kind: 'img', url: url ? toAbsoluteUrl(url, base) : null });
    } else if (element.tagName === 'CANVAS') {
      candidates.push({ ...common, kind: 'canvas', url: null });
    } else {
      const style = element.getAttribute('style') ?? '';
      const match = BACKGROUND_URL.exec(style);
      const raw = match?.[2];
      if (raw && !raw.startsWith('data:')) {
        candidates.push({ ...common, kind: 'background', url: toAbsoluteUrl(raw, base) });
      }
    }
  });
  return candidates;
}
