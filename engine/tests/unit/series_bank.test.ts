import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { fetchFullList, findSeries, readJsonReply, SERIES_LAYOUTS, type JsonListSpec, type SeriesLayout } from '../../src/series';
import { SERIES_PAGES, type SeriesPage } from '../series_pages';

function documentOf(html: string, url: string): Document {
  const window = new Window({ url });
  window.document.write(html);
  return window.document as unknown as Document;
}

async function readAll(page: SeriesPage, reply: (path: string) => string | null) {
  const document = documentOf(page.html, page.url);
  const found = findSeries(document, page.url);
  if (found?.layout == null) throw new Error(`no layout for ${page.url}`);
  const full = await fetchFullList(document, page.url, found.layout, found.listing.chapters, async (request) => {
    const url = new URL(request.url);
    return reply(url.pathname + url.search);
  });
  return { listing: found.listing, full };
}

describe('site layouts', () => {
  for (const page of SERIES_PAGES) {
    it(`${page.layout}: ${new URL(page.url).host}`, async () => {
      const { listing, full } = await readAll(page, (path) => page.replies?.[path] ?? null);
      expect(listing.layoutId).toBe(page.layout);
      expect(listing.title).toBe('Solo Hero');
      expect(full.incomplete).toBe(false);
      expect(full.chapters.map((chapter) => chapter.number)).toEqual(page.numbers);
      expect(full.chapters[0]?.url).toBe(page.first);
    });
  }

  it('has a page for every site layout, and unique ids', () => {
    const ids = SERIES_LAYOUTS.map((layout) => layout.id);
    expect(new Set(ids).size).toBe(ids.length);
    const covered = new Set([...SERIES_PAGES.map((page) => page.layout), 'weebcentral', 'madara', 'mangathemesia']);
    expect(ids.filter((id) => !covered.has(id))).toEqual([]);
  });

  it('leaves pages that are not a comic home page alone', () => {
    const url = 'https://www.natomanga.com/genre/action';
    const html = '<div class="manga-info-top"><h1>Action</h1></div><a href="/manga/a/chapter-1">Chapter 1</a>';
    expect(findSeries(documentOf(html, url), url)).toBeNull();
  });
});

describe('full list walk', () => {
  const pageOf = (layout: string): SeriesPage => SERIES_PAGES.find((page) => page.layout === layout)!;

  it('says the list is incomplete when a later page fails, and keeps what it has', async () => {
    const page = pageOf('zinmanga');
    const { full } = await readAll(page, (path) => (path.endsWith('page=1') ? (page.replies?.[path] ?? null) : null));
    expect(full.chapters.map((chapter) => chapter.number)).toEqual([3, 2]);
    expect(full.incomplete).toBe(true);
  });

  it('falls back to the visible chapters when every request fails', async () => {
    const { full } = await readAll(pageOf('zinmanga'), () => null);
    expect(full).toMatchObject({ source: null, incomplete: true });
    expect(full.chapters.map((chapter) => chapter.number)).toEqual([3]);
  });

  it('survives a reply that is not JSON', async () => {
    const { full } = await readAll(pageOf('mangabox'), () => '<html>Just a moment</html>');
    expect(full).toMatchObject({ chapters: [], source: null, incomplete: true });
  });
});

describe('JSON lists are untrusted', () => {
  const layout: SeriesLayout = { id: 't', hosts: ['site.test'], title: 'h1', rows: 'a', fullList: [] };
  const spec: JsonListSpec = { kind: 'json', path: '/api', items: 'data', chapterUrl: '{:url}', label: 'name' };
  const read = (reply: unknown) => readJsonReply(reply, layout, spec, 'https://site.test/manga/x');

  it('drops items on other sites, script addresses, missing fields and duplicates', () => {
    const data = [
      { url: 'https://evil.test/chapter-1', name: 'Chapter 1' },
      { url: 'javascript:alert(1)', name: 'Chapter 2' },
      { name: 'Chapter 3' },
      null,
      { url: '/x/chapter-4', name: 'Chapter 4' },
      { url: '/x/chapter-4', name: 'Again' },
      { url: '/x/chapter-5', name: { nested: true } },
    ];
    expect(read({ data }).map((chapter) => [chapter.url, chapter.label])).toEqual([
      ['https://site.test/x/chapter-4', 'Chapter 4'],
      ['https://site.test/x/chapter-5', 'Chapter 5'],
    ]);
  });

  it('gives nothing for a reply of another shape', () => {
    for (const reply of [null, 'x', {}, { data: {} }, { data: 'x' }]) expect(read(reply)).toEqual([]);
  });
});
