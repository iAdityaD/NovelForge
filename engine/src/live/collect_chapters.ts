/**
 * Presses through a chapter list's numbered page buttons and gathers every
 * chapter (protocol v6 `collectChapters`). Runs in a page the app loads off
 * screen; each press waits for the list to change before reading it.
 */

import type { TitleChapter } from '../model';
import { findChapterPager, MAX_PAGER_PAGES } from '../extract/title/chapter_pager';
import { findChapterLinks, sortChapters } from '../extract/title/title_info';

export interface CollectedChapters {
  readonly chapters: readonly TitleChapter[];
  /** False when a page did not load or the pager vanished early. */
  readonly complete: boolean;
}

/** How long one list page may take to show up. */
export const PAGE_WAIT_MS = 6000;
const POLL_MS = 100;

function signatureOf(chapters: readonly TitleChapter[]): string {
  return chapters.map((chapter) => chapter.url).join('\n');
}

function press(element: Element): void {
  if (element instanceof HTMLElement) element.click();
  else element.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
}

export async function collectChapters(
  document: Document,
  pageUrl: () => string,
  sleep: (ms: number) => Promise<void>,
): Promise<CollectedChapters> {
  const merged = new Map<string, TitleChapter>();
  const add = (chapters: readonly TitleChapter[]): void => {
    for (const chapter of chapters) if (!merged.has(chapter.url)) merged.set(chapter.url, chapter);
  };
  let current = findChapterLinks(document, pageUrl());
  add(current);
  const first = findChapterPager(document, pageUrl(), new Set(current.map((c) => c.url)));
  if (!first) return { chapters: sortChapters([...merged.values()]), complete: true };

  const start = first.pager.current;
  const visited = new Set<number>([start]);
  let complete = true;
  let shown = start;
  for (let guard = 0; guard < MAX_PAGER_PAGES; guard++) {
    const found = findChapterPager(document, pageUrl(), new Set(current.map((c) => c.url)), { anyStart: true });
    if (!found) {
      complete = false;
      break;
    }
    const next = [...found.buttons.keys()].filter((n) => !visited.has(n)).sort((a, b) => a - b)[0];
    if (next === undefined) break;
    visited.add(next);
    const before = signatureOf(current);
    const button = found.buttons.get(next);
    if (!button) break;
    press(button);
    let changed = false;
    for (let waited = 0; waited < PAGE_WAIT_MS; waited += POLL_MS) {
      await sleep(POLL_MS);
      const now = findChapterLinks(document, pageUrl());
      if (now.length > 0 && signatureOf(now) !== before) {
        current = now;
        changed = true;
        break;
      }
    }
    if (!changed) {
      complete = false;
      continue;
    }
    shown = next;
    add(current);
  }
  // Put the list back where it was (best effort; the page is off screen).
  if (shown !== start) {
    const found = findChapterPager(document, pageUrl(), new Set(current.map((c) => c.url)), { anyStart: true });
    const button = found?.buttons.get(start);
    if (button) press(button);
  }
  return { chapters: sortChapters([...merged.values()]), complete };
}
