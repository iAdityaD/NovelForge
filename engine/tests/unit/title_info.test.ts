import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { coverScore, extractTitleInfo, findChapterLinks, findTags, isTagLink } from '../../src/extract/title/title_info';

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

  it('keeps a chapter number apart from the time span next to it', () => {
    const document = documentOf(
      '<a href="/series/x/chapter-27"><span>Ch. 27</span><span class="time">2 months ago</span></a>',
    );
    expect(findChapterLinks(document, 'https://site.test/series/x/').map((chapter) => chapter.number)).toEqual([27]);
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

describe('findTags', () => {
  const parse = (html: string): Document => documentOf(html, 'https://read.test/manga/hero');

  it('takes genre and tag links of the series, not the site menu', () => {
    const document = parse(`
      <nav><a href="/genres/romance">Romance</a></nav>
      <div class="info">
        <a href="/genres/action">Action</a>, <a href="/genres/school-life">School Life</a>
        <a href="/tag/action">action</a> <a href="/browse?genre=drama">Drama</a>
        <a href="/genres">All genres</a> <a href="https://elsewhere.test/genres/x">X</a>
      </div>`);
    expect(findTags(document, 'https://read.test/manga/hero')).toEqual(['Action', 'School Life', 'Drama']);
  });

  it('gives nothing on a genre directory', () => {
    const links = Array.from({ length: 30 }, (_, i) => `<a href="/genres/g${i}">Genre ${i}</a>`).join(' ');
    expect(findTags(parse(`<main>${links}</main>`), 'https://read.test/manga/hero')).toEqual([]);
  });

  it('recognises single-tag links only', () => {
    expect(isTagLink('/genres/action')).toBe(true);
    expect(isTagLink('/manga-tag/isekai/')).toBe(true);
    expect(isTagLink('/manga-genre/')).toBe(false);
    expect(isTagLink('/genres')).toBe(false);
    expect(isTagLink('/search?genre=drama')).toBe(true);
    expect(isTagLink('/manga/hero/chapter-1')).toBe(false);
  });
});

describe('series chapter list', () => {
  it("keeps only the page's own series when a sidebar lists other series' chapters", () => {
    const own = Array.from({ length: 10 }, (_, n) => `<a href="/chapter/clover_138/chapter-${n + 1}">#${n + 1} - Page ${n + 1}</a>`).join('');
    const sidebar = '<a href="/chapter/one-piece_142/chapter-1201">One Piece #1201</a><a href="/chapter/emperor/chapter-944">#944</a>';
    const document = documentOf(own + sidebar, 'https://site.test/manga/clover_138');
    const chapters = findChapterLinks(document, 'https://site.test/manga/clover_138');
    expect(chapters).toHaveLength(10);
    expect(chapters[0]?.number).toBe(10);
  });
});
