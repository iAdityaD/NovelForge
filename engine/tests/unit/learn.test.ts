import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { analyzePage } from '../../src/analyze';
import { learnRecipe, parseLearnedRecipe } from '../../src/recipes/learn';
import { recipeFromLearned } from '../../src/recipes/recipe';

function documentOf(body: string, url: string): Document {
  const window = new Window({ url });
  window.document.write(`<!doctype html><html><head><title>Hero 12</title></head><body>${body}</body></html>`);
  return window.document as unknown as Document;
}

const SITE = 'https://site.test';
const page = (chapter: number, n: number): string =>
  `<img src="https://cdn.site.test/hero/${chapter}/${n}.jpg" width="800" height="1200">`;
const nav = (chapter: number): string =>
  `<div class="chapter-nav"><a class="btn-prev" href="${SITE}/hero/chapter-${chapter - 1}">Previous chapter</a>` +
  `<a class="btn-next" href="${SITE}/hero/chapter-${chapter + 1}">Next chapter</a></div>`;
const chapterPage = (chapter: number, pages: number): string =>
  `<header><img src="${SITE}/logo.png" width="120" height="40"></header>${nav(chapter)}` +
  `<div class="viewer"><div class="strip">${Array.from({ length: pages }, (_, i) => page(chapter, i + 1)).join('')}</div></div>` +
  `${nav(chapter)}`;

describe('learned recipes', () => {
  it('a sure chapter page teaches its container and nav links', () => {
    const url = `${SITE}/hero/chapter-12`;
    const document = documentOf(chapterPage(12, 6), url);
    const analysis = analyzePage(document, url);
    expect(analysis.kind).toBe('chapter_images');
    expect(analysis.learned).toEqual({ pages: 'div.strip', next: 'a.btn-next', prev: 'a.btn-prev' });
  });

  it('what was learned finds a page the heuristics are unsure about', () => {
    const url = `${SITE}/hero/chapter-13`;
    // One strip and a related grid of big covers: the heuristics alone
    // take the covers.
    const related = Array.from(
      { length: 6 },
      (_, i) => `<a href="${SITE}/other-${i}"><img src="https://cdn.site.test/covers/${i}.jpg" width="400" height="560"></a>`,
    ).join('');
    const body = chapterPage(13, 1).replace('</div></div>', `</div></div><section class="related">${related}</section>`);
    const learned = recipeFromLearned({ pages: 'div.strip', next: 'a.btn-next', prev: 'a.btn-prev' });
    const analysis = analyzePage(documentOf(body, url), url, () => 0, null, [learned]);
    expect(analysis.kind).toBe('chapter_images');
    expect(analysis.extraction?.pages.map((p) => p.url)).toEqual(['https://cdn.site.test/hero/13/1.jpg']);
    expect(analysis.extraction?.nav.next?.url).toBe(`${SITE}/hero/chapter-14`);
    expect(analysis.signals).toContain('recipe:learned');
    expect(analysis.learned).toBeUndefined();
  });

  it('a sure series page teaches its chapter list', () => {
    const url = `${SITE}/hero/`;
    const items = Array.from(
      { length: 8 },
      (_, i) => `<li><a href="${SITE}/hero/chapter-${8 - i}">Chapter ${8 - i}</a></li>`,
    ).join('');
    const document = documentOf(
      `<h1>Hero</h1><img src="https://cdn.site.test/covers/hero.jpg" width="300" height="420" alt="Hero">` +
        `<div class="box"><ul class="chapters">${items}</ul></div>`,
      url,
    );
    const analysis = analyzePage(document, url);
    expect(analysis.kind).toBe('title_details');
    expect(analysis.learned).toEqual({ chapters: 'ul.chapters' });
  });

  it('never learns positions or unsure pages', () => {
    const url = `${SITE}/hero/chapter-12`;
    const body = `<div><div>${page(12, 1)}${page(12, 2)}${page(12, 3)}</div></div><div><div>x</div></div>`;
    const document = documentOf(body, url);
    const analysis = analyzePage(document, url);
    expect(analysis.learned?.pages).toBeUndefined();
    expect(learnRecipe(document, { ...analysis, confidence: { ...analysis.confidence, [analysis.kind]: 0.5 } })).toBeNull();
  });

  it('checks recipes from the app field by field', () => {
    expect(parseLearnedRecipe({ pages: 'div.strip', next: 5, prev: '', chapters: 'x'.repeat(600) })).toEqual({
      pages: 'div.strip',
    });
    expect(parseLearnedRecipe({ next: null })).toBeNull();
    expect(parseLearnedRecipe('div')).toBeNull();
  });
});
