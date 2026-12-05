import { describe, expect, it } from 'vitest';
import { seriesKeyOf, statsOfChapterUrls } from '../../src/classify/chapter_links';

describe('seriesKeyOf', () => {
  it('cuts the path at the chapter part', () => {
    expect(seriesKeyOf('https://a.test/chapter/black-clover_138/chapter-392.5')).toBe('a.test/chapter/black-clover_138');
    expect(seriesKeyOf('https://a.test/title/x-y/chapter/y4ypq50')).toBe('a.test/title/x-y');
    expect(seriesKeyOf('https://a.test/legend/chapter-6492end-finale.html')).toBe('a.test/legend');
    expect(seriesKeyOf('https://a.test/read/hero/en/chapter-14')).toBe('a.test/read/hero/en');
    expect(seriesKeyOf('https://a.test/series/hero/ep-3')).toBe('a.test/series/hero');
  });

  it('is null for pages that name no chapter', () => {
    expect(seriesKeyOf('https://a.test/manga/hero')).toBeNull();
    expect(seriesKeyOf('https://a.test/chapter-5.html')).toBeNull();
    expect(seriesKeyOf('https://a.test/genre/action')).toBeNull();
  });
});

describe('statsOfChapterUrls', () => {
  const chaptersOf = (series: string, count: number): string[] =>
    Array.from({ length: count }, (_, index) => `https://a.test/${series}/chapter-${index + 1}.html`);

  it('a series page links many chapters of itself', () => {
    const stats = statsOfChapterUrls(chaptersOf('lord', 40), 'https://a.test/lord.html');
    expect(stats).toMatchObject({ largestSeries: 40, seriesCount: 1, pageIsSeries: true, pageIsChapter: false });
  });

  it('a site home links a few chapters each of many series', () => {
    const urls = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'].flatMap((series) => chaptersOf(series, 2));
    const stats = statsOfChapterUrls(urls, 'https://a.test/');
    expect(stats).toMatchObject({ total: 20, seriesCount: 10, largestSeries: 2, pageIsSeries: false });
  });

  it('a chapter page is one of the chapters it links', () => {
    const stats = statsOfChapterUrls(chaptersOf('lord', 40), 'https://a.test/lord/chapter-41.html');
    expect(stats.pageIsChapter).toBe(true);
  });

  it('matches a series page by its slug under another folder', () => {
    const urls = Array.from({ length: 5 }, (_, n) => `https://a.test/chapter/clover_138/chapter-${n}`);
    expect(statsOfChapterUrls(urls, 'https://a.test/manga/clover_138').pageIsSeries).toBe(true);
  });
});
