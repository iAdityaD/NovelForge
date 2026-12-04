import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { coverScore, extractTitleInfo, findChapterLinks } from '../../src/extract/title/title_info';

function documentOf(html: string, url = 'https://site.test/series/x/'): Document {
  const window = new Window({ url });
  window.document.write(`<!doctype html><html><head></head><body>${html}</body></html>`);
  return window.document as unknown as Document;
}

describe('title pages', () => {
  it('scores portrait covers with hints and rejects banners and icons', () => {
    const base = { hint: '', altMatchesTitle: false, insideLink: false, domIndex: 0 };
    expect(coverScore({ ...base, width: 200, height: 290 })).toBe(2);
    expect(coverScore({ ...base, width: 800, height: 200 })).toBeNull();
    expect(coverScore({ ...base, width: 40, height: 60 })).toBeNull();
    expect(coverScore({ ...base, width: 200, height: 290, hint: 'summary_image', altMatchesTitle: true })).toBe(8);
    expect(coverScore({ ...base, width: 200, height: 290, insideLink: true })).toBe(0);
  });

  it('keeps same-site chapter links once, newest first', () => {
    const document = documentOf(`
      <a href="/series/x/ch-2">Chapter 2</a>
      <a href="/series/x/ch-10">Chapter 10</a>
      <a href="/series/x/ch-2#comments">Chapter 2 comments</a>
      <a href="https://elsewhere.test/series/x/ch-11">Chapter 11</a>
      <a href="/series/x/ch-1">Read first</a>
      <a href="/about">About us</a>`);
    expect(findChapterLinks(document, 'https://site.test/series/x/').map((chapter) => chapter.url)).toEqual([
      'https://site.test/series/x/ch-10',
      'https://site.test/series/x/ch-2',
      'https://site.test/series/x/ch-1',
    ]);
  });

  it('falls back to og:image and the heading', () => {
    const document = documentOf('<h1>Star Pilot</h1><a href="/series/x/chapter-3">Chapter 3</a>');
    const meta = document.createElement('meta');
    meta.setAttribute('property', 'og:image');
    meta.setAttribute('content', '/img/star-pilot.jpg');
    document.head.appendChild(meta);
    const title = extractTitleInfo(document, 'https://site.test/series/x/', undefined);
    expect(title?.name).toBe('Star Pilot');
    expect(title?.coverUrl).toBe('https://site.test/img/star-pilot.jpg');
    expect(title?.chapters).toHaveLength(1);
  });

  it('has no title without a name', () => {
    expect(extractTitleInfo(documentOf('<p>nothing</p>'), 'https://site.test/', undefined)).toBeUndefined();
  });
});
