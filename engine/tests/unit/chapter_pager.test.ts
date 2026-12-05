import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { findChapterPager, pagerNumberOf } from '../../src/extract/title/chapter_pager';
import { findChapterLinks } from '../../src/extract/title/title_info';
import { collectChapters } from '../../src/live/collect_chapters';

const SITE = 'https://read.test';
const PAGES: Record<number, number[]> = { 1: [9, 8, 7], 2: [6, 5, 5, 4], 3: [3, 2, 1] };

function rows(n: number): string {
  const seen = new Map<number, number>();
  return (PAGES[n] ?? [])
    .map((chapter) => {
      const times = (seen.get(chapter) ?? 0) + 1;
      seen.set(chapter, times);
      return `<li><a href="${SITE}/read/x/chapter-${chapter}${times > 1 ? '-v2' : ''}">Ch. ${chapter}</a></li>`;
    })
    .join('');
}

function cells(current: number, total = 3): string {
  let html = '';
  for (let n = 1; n <= total; n++) {
    html +=
      n === current
        ? `<li class="active"><span>${n}</span></li>`
        : `<li><a href="#" data-page="${n}">${n}</a></li>`;
  }
  return html;
}

/** A series page whose list pages load in place, starting on [start]. */
function seriesPage(start: number, options: { failOn?: number } = {}): { document: Document; window: Window } {
  const window = new Window({ url: `${SITE}/manga/x` });
  const document = window.document;
  document.write(
    `<!doctype html><html><body><h1>X</h1><section><ul id="list">${rows(start)}</ul>` +
      `<ul id="pager">${cells(start)}</ul></section>` +
      `<aside><button>1</button><button>2</button></aside></body></html>`,
  );
  const pager = document.getElementById('pager');
  pager?.addEventListener('click', (event) => {
    const target = (event.target as unknown as Element).closest('[data-page]');
    if (!target) return;
    event.preventDefault();
    const n = Number(target.getAttribute('data-page'));
    if (n === options.failOn) return;
    window.setTimeout(() => {
      const list = document.getElementById('list');
      if (list) list.innerHTML = rows(n);
      if (pager) pager.innerHTML = cells(n);
    }, 30);
  });
  return { document: document as unknown as Document, window };
}

const sleep = (ms: number): Promise<void> => new Promise((resolve) => setTimeout(resolve, ms));

describe('chapter list pager', () => {
  it('reads only bare page numbers', () => {
    expect(pagerNumberOf(' 2 ')).toBe(2);
    expect(pagerNumberOf('Next')).toBeNull();
    expect(pagerNumberOf('Ch. 2')).toBeNull();
    expect(pagerNumberOf('0')).toBeNull();
  });

  it('finds the buttons under the list, not the sidebar, and the current page', () => {
    const { document } = seriesPage(2);
    const chapters = findChapterLinks(document, `${SITE}/manga/x`);
    const found = findChapterPager(document, `${SITE}/manga/x`, new Set(chapters.map((c) => c.url)));
    expect(found?.pager).toEqual({ count: 3, current: 2 });
    expect([...(found?.buttons.keys() ?? [])].sort()).toEqual([1, 2, 3]);
  });

  it('ignores pagers whose numbers are real page links', () => {
    const window = new Window({ url: `${SITE}/manga/x` });
    window.document.write(
      `<ul>${rows(1)}</ul><nav><a href="${SITE}/manga/x?page=1">1</a><a href="${SITE}/manga/x?page=2">2</a></nav>`,
    );
    const document = window.document as unknown as Document;
    const chapters = findChapterLinks(document, `${SITE}/manga/x`);
    expect(findChapterPager(document, `${SITE}/manga/x`, new Set(chapters.map((c) => c.url)))).toBeNull();
  });

  it('presses every page and keeps each chapter once, newest first', async () => {
    const { document } = seriesPage(2);
    const result = await collectChapters(document, () => `${SITE}/manga/x`, sleep);
    expect(result.complete).toBe(true);
    expect(result.chapters.map((c) => c.number)).toEqual([9, 8, 7, 6, 5, 5, 4, 3, 2, 1]);
    // Put back on the page it started on.
    await sleep(80);
    expect(document.querySelector('#pager .active')?.textContent).toBe('2');
  });

  it('says incomplete when a page never loads', async () => {
    const { document } = seriesPage(1, { failOn: 2 });
    const result = await collectChapters(document, () => `${SITE}/manga/x`, (ms) => sleep(Math.min(ms, 5)));
    expect(result.complete).toBe(false);
    expect(result.chapters.map((c) => c.number)).toEqual([9, 8, 7, 3, 2, 1]);
  });
});
