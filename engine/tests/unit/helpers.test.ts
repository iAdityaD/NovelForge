import { describe, expect, it } from 'vitest';
import { compareNatural } from '../../src/util/natural_sort';
import { fileNumberOf, pathPrefixOf, siteOf, withoutHash, withoutQuery } from '../../src/util/url';
import {
  extractChapterLabel,
  parseChapterNumber,
  parseChapterNumberFromUrl,
} from '../../src/extract/meta/chapter_number';
import { cleanTitle, withoutSeoWords } from '../../src/extract/meta/metadata';

describe('compareNatural', () => {
  it('sorts numbers by value, never alphabetically', () => {
    expect(['p10.jpg', 'p2.jpg', 'p1.jpg'].sort(compareNatural)).toEqual(['p1.jpg', 'p2.jpg', 'p10.jpg']);
    expect(['001.jpg', '010.jpg', '002.jpg'].sort(compareNatural)).toEqual(['001.jpg', '002.jpg', '010.jpg']);
  });
});

describe('url helpers', () => {
  it('finds the site of a host', () => {
    expect(siteOf('https://img.cdn.example.com/a.jpg')).toBe('example.com');
    expect(siteOf('https://manga.example.co.uk/x')).toBe('example.co.uk');
  });

  it('extracts folders, numbers and comparison keys', () => {
    expect(pathPrefixOf('https://cdn.x/a/b/001.jpg')).toBe('cdn.x/a/b/');
    expect(fileNumberOf('https://cdn.x/ch-12/p_012.webp')).toBe(12);
    expect(fileNumberOf('https://cdn.x/cover.jpg')).toBeNull();
    expect(withoutQuery('https://cdn.x/1.jpg?w=400')).toBe('https://cdn.x/1.jpg');
    expect(withoutHash('https://x/v?ep=2#top')).toBe('https://x/v?ep=2');
  });
});

describe('chapter numbers', () => {
  it.each([
    ['Chapter 10.5', 10.5],
    ['Ch. 10 Part 2', 10],
    ['Episode 3', 3],
    ['Capítulo 7', 7],
    ['英雄 第10話', 10],
    ['10화', 10],
    ['No number here', null],
  ])('parses %s', (label, expected) => {
    expect(parseChapterNumber(label)).toBe(expected);
  });

  it('builds readable labels', () => {
    expect(extractChapterLabel('Hero Ch. 10 Part 2 - Site')).toBe('Chapter 10 Part 2');
    expect(extractChapterLabel('Ep. 12 - The Test')).toBe('Episode 12');
    expect(extractChapterLabel('第12話')).toBe('第12話');
  });

  it.each([
    ['https://x.test/manga/hero/chapter-110', 110],
    ['https://x.test/manga/hero/chapter-10-5/', 10.5],
    ['https://x.test/read/hero/ch_7', 7],
    ['https://x.test/webtoon/hero/episode-12', 12],
    ['https://x.test/manga/hero/45', 45],
    ['https://x.test/manga/hero', null],
  ])('reads %s', (url, expected) => {
    expect(parseChapterNumberFromUrl(url)).toBe(expected);
  });
});

describe('cleanTitle', () => {
  it('drops chapter parts and site names', () => {
    expect(cleanTitle('Solo Leveling Chapter 110 - MangaSite')).toBe('Solo Leveling');
    expect(cleanTitle('Ep. 12 - The Test | Hero Academy')).toBe('Hero Academy');
    expect(cleanTitle('MangaSite | Hero', 'MangaSite')).toBe('Hero');
  });
});

describe('chapter numbers from real sites', () => {
  it('reads rows that start with the number', async () => {
    const { parseChapterNumber, extractChapterLabel } = await import('../../src/extract/meta/chapter_number');
    // MangaHub: the URL holds an id, the row text the number.
    expect(parseChapterNumber('# 390 - Page 390 04-30-2026')).toBe(390);
    expect(extractChapterLabel('# 392.5 - Page 392.5')).toBe('Chapter 392.5');
    // NovelFull: "C157 - 157 - Title".
    expect(parseChapterNumber('C157 - 157 - 2 Mos')).toBe(157);
    expect(parseChapterNumber('Chapter 12')).toBe(12);
  });

  it('does not read a repeated number in the URL as a decimal', async () => {
    const { parseChapterNumberFromUrl } = await import('../../src/extract/meta/chapter_number');
    expect(parseChapterNumberFromUrl('https://a.test/lord/chapter-157-157-2-mos.html')).toBe(157);
    expect(parseChapterNumberFromUrl('https://a.test/x/chapter-10-5')).toBe(10.5);
    expect(parseChapterNumberFromUrl('https://a.test/x/chapter-6492end-chapter-6492-finale.html')).toBe(6492);
  });
});

describe('search-engine titles', () => {
  it('drops the wording around the name, and only with its tail', () => {
    expect(cleanTitle('Read Black Clover Manga Online for Free')).toBe('Black Clover');
    expect(withoutSeoWords('Solo Leveling Manhwa Online Free')).toBe('Solo Leveling');
    expect(withoutSeoWords('Lord of Time Novel Read Online')).toBe('Lord of Time');
    expect(withoutSeoWords('Read or Die')).toBe('Read or Die');
    expect(withoutSeoWords('Free')).toBe('Free');
  });
});
