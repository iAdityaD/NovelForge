import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { findNavButton, scoreNavButton } from '../../src/extract/nav/navigation';
import { findPagination, pageNumberOfText, totalOfText, type PageLink } from '../../src/extract/nav/pagination';

const chapter = 'https://read.test/manga/hero/chapter-12';
const options = { maxPages: 500, rejectChapterNumbers: true };

function links(entries: ReadonlyArray<[string, string]>): PageLink[] {
  return entries.map(([url, text]) => ({ url, text }));
}

describe('page numbers in link text', () => {
  it('reads bare numbers, "page N" and "N/total"', () => {
    expect(pageNumberOfText('2')).toBe(2);
    expect(pageNumberOfText('Page 3')).toBe(3);
    expect(pageNumberOfText('4 / 60')).toBe(4);
    expect(pageNumberOfText('[5]')).toBe(5);
    expect(pageNumberOfText('Chapter 2')).toBeNull();
    expect(pageNumberOfText('Next')).toBeNull();
    expect(totalOfText('1/60')).toBe(60);
    expect(totalOfText('Page 3 of 12')).toBe(12);
  });
});

describe('findPagination', () => {
  it('fills a query pattern up to the highest page', () => {
    const result = findPagination(
      links([
        [`${chapter}?page=2`, '2'],
        [`${chapter}?page=3`, '3'],
        [`${chapter}?page=6`, '6'],
      ]),
      chapter,
      options,
    );
    expect(result?.current).toBe(1);
    expect(result?.urls).toEqual([
      chapter,
      `${chapter}?page=2`,
      `${chapter}?page=3`,
      `${chapter}?page=4`,
      `${chapter}?page=5`,
      `${chapter}?page=6`,
    ]);
  });

  it('finds the current page in a path pattern', () => {
    const result = findPagination(
      links([
        [`${chapter}/1`, '1'],
        [`${chapter}/3`, '3'],
      ]),
      `${chapter}/2`,
      options,
    );
    expect(result).toEqual({ current: 2, urls: [`${chapter}/1`, `${chapter}/2`, `${chapter}/3`] });
  });

  it('uses the total from "1/60" options', () => {
    const result = findPagination(
      links([
        [`${chapter}?p=1`, '1/8'],
        [`${chapter}?p=2`, '2/8'],
      ]),
      `${chapter}?p=1`,
      options,
    );
    expect(result?.urls).toHaveLength(8);
    expect(result?.urls[7]).toBe(`${chapter}?p=8`);
  });

  it('ignores chapter lists made of bare numbers', () => {
    expect(
      findPagination(
        links([
          ['https://read.test/manga/hero/chapter-11', '11'],
          ['https://read.test/manga/hero/chapter-13', '13'],
        ]),
        chapter,
        options,
      ),
    ).toBeUndefined();
  });

  it('ignores the pager of another list', () => {
    expect(
      findPagination(
        links([
          ['https://read.test/latest?page=2', '2'],
          ['https://read.test/latest?page=3', '3'],
        ]),
        'https://read.test/manga/hero',
        options,
      ),
    ).toBeUndefined();
  });

  it('needs two numbered links', () => {
    expect(findPagination(links([[`${chapter}?page=2`, '2']]), chapter, options)).toBeUndefined();
  });

  it('caps the number of pages', () => {
    const result = findPagination(
      links([
        [`${chapter}?page=2`, '2'],
        [`${chapter}?page=900`, '900'],
      ]),
      chapter,
      { ...options, maxPages: 10 },
    );
    expect(result?.urls).toHaveLength(10);
  });
});

describe('next / previous buttons', () => {
  it('scores words, arrows and classes, not "next page"', () => {
    expect(scoreNavButton('next chapter', '', 'next')).toBeGreaterThanOrEqual(3);
    expect(scoreNavButton('›', 'btn btn-next', 'next')).toBeGreaterThanOrEqual(3);
    expect(scoreNavButton('next page', '', 'next')).toBeLessThan(3);
    expect(scoreNavButton('previous chapter', '', 'next')).toBeLessThan(3);
  });

  it('finds an enabled button and skips disabled ones', () => {
    const window = new Window({ url: chapter });
    window.document.body.innerHTML = `
      <button class="btn-next" disabled>Next</button>
      <a role="button" class="go-next">Next chapter</a>
      <button class="btn-prev">‹</button>`;
    const document = window.document as unknown as Document;
    expect(findNavButton(document, 'next')?.className).toBe('go-next');
    expect(findNavButton(document, 'prev')?.className).toBe('btn-prev');
    void window.happyDOM.close();
  });
});
