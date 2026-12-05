/**
 * The next page that has no image yet (protocol v7 `loadPending`): the
 * first empty page box after the pages found, or the first image still
 * waiting for its real source. Bringing it near the screen makes readers
 * that load images on approach create or load it.
 */

import type { ChapterExtraction } from '../model';
import { emptySlots } from '../extract/images/page_slots';
import { resolveImageSource } from '../extract/images/resolve';
import { attributesOf } from '../dom/elements';

function query(document: Document, selector: string | undefined): Element | null {
  if (!selector) return null;
  try {
    return document.querySelector(selector);
  } catch {
    return null;
  }
}

export function nextPendingElement(document: Document, extraction: ChapterExtraction | undefined): Element | null {
  if (!extraction || extraction.pendingCount === 0) return null;
  const container = query(document, extraction.containerSelector);
  if (container === null) return null;
  const pageImages = extraction.pages
    .map((page) => query(document, page.sourceSelector))
    .filter((element): element is Element => element !== null);
  const slot = emptySlots(container, pageImages)[0];
  if (slot) return slot;
  for (const image of Array.from(container.querySelectorAll('img'))) {
    const { url } = resolveImageSource(attributesOf(image), (image as HTMLImageElement).currentSrc || '');
    if (url === null) return image;
  }
  return null;
}
