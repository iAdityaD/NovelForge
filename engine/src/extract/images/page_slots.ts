/**
 * Page slots without an image yet (ENGINE.md §3.5). Some readers put one
 * box per page in the chapter (numbered, already sized) and only create
 * the image when the box comes near the screen. Counting images alone then
 * sees a handful of pages; counting the boxes gives the real length.
 */

/** The direct child of [container] that holds [element], if any. */
function slotOf(element: Element, container: Element): Element | null {
  let current: Element | null = element;
  while (current && current.parentElement !== container) current = current.parentElement;
  return current && current !== element ? current : null;
}

/** A slot's kind: its tag and first class name (modifiers like `--loaded` differ). */
function slotKind(element: Element): string {
  const firstClass = (element.getAttribute('class') ?? '').trim().split(/\s+/)[0] ?? '';
  return `${element.tagName.toLowerCase()}.${firstClass}`;
}

function pageKindOf(container: Element, pageImages: readonly Element[]): string | null {
  const kinds = new Map<string, number>();
  for (const image of pageImages) {
    const slot = slotOf(image, container);
    if (slot === null) continue;
    const kind = slotKind(slot);
    kinds.set(kind, (kinds.get(kind) ?? 0) + 1);
  }
  let pageKind: string | null = null;
  let most = 1;
  for (const [kind, count] of kinds) {
    if (count > most) {
      most = count;
      pageKind = kind;
    }
  }
  return pageKind === null || pageKind.endsWith('.') ? null : pageKind;
}

const IMAGE_INSIDE = 'img[src], img[data-src], picture, canvas';

/** Page boxes in [container] with no image yet, in page order. */
export function emptySlots(container: Element, pageImages: readonly Element[]): Element[] {
  const pageKind = pageKindOf(container, pageImages);
  if (pageKind === null) return [];
  return Array.from(container.children).filter(
    (child) => slotKind(child) === pageKind && child.querySelector(IMAGE_INSIDE) === null,
  );
}

/**
 * Boxes in [container] that look like the boxes holding [pageImages] but
 * hold no image yet. Needs at least two pages in boxes of one kind.
 */
export function countEmptySlots(container: Element, pageImages: readonly Element[]): number {
  return emptySlots(container, pageImages).length;
}
