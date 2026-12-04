import { describe, expect, it } from 'vitest';
import { compareNatural } from '../../src/util/natural_sort';
import { fileNumberOf, pathPrefixOf, siteOf, withoutHash, withoutQuery } from '../../src/util/url';
import {
  extractChapterLabel,
  parseChapterNumber,
  parseChapterNumberFromUrl,
} from '../../src/extract/meta/chapter_number';
import { cleanTitle } from '../../src/extract/meta/metadata';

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
