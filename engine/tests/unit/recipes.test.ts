import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { analyzePage } from '../../src/analyze';
import { detectRecipe, matchFirst, readRecipe, type Recipe } from '../../src/recipes/recipe';
import { THEME_RECIPES } from '../../src/recipes/themes';

function documentOf(html: string, url = 'https://site.test/manga/x/chapter-3/'): Document {
  const window = new Window({ url });
  window.document.write(html);
  return window.document as unknown as Document;
}

const page = (n: number): string =>
  `<img src="https://cdn.site.test/x/ch3/${n}.jpg" width="800" height="1200">`;

describe('recipes', () => {
  it('detects a theme by its marks and not otherwise', () => {
    const madara = documentOf('<link rel="stylesheet" href="/wp-content/themes/madara/style.css"><p>x</p>');
    expect(detectRecipe(madara, THEME_RECIPES)?.id).toBe('madara');
    const themesia = documentOf('<div id="readerarea"></div>');
    expect(detectRecipe(themesia, THEME_RECIPES)?.id).toBe('mangathemesia');
    expect(detectRecipe(documentOf('<div class="reader"></div>'), THEME_RECIPES)).toBeNull();
  });

  it('ignores selectors that are invalid or too long', () => {
    const document = documentOf('<p>x</p>');
    expect(matchFirst(document, 'p[')).toBeNull();
    expect(matchFirst(document, `p${' '.repeat(600)}`)).toBeNull();
    const broken: Recipe = { id: 'broken', detect: ['::nope', 'p'], chapter: { pages: '[[' } };
    expect(detectRecipe(document, [broken])?.id).toBe('broken');
    expect(readRecipe(document, broken).pages).toBeNull();
  });

  it('reads pages from the recipe and says so in the signals', () => {
    const document = documentOf(
      `<div id="readerarea">${page(1)}${page(2)}</div><aside>${page(9)}</aside>`,
    );
    const analysis = analyzePage(document, document.URL);
    expect(analysis.kind).toBe('chapter_images');
    expect(analysis.extraction?.pages.map((p) => p.url)).toEqual([
      'https://cdn.site.test/x/ch3/1.jpg',
      'https://cdn.site.test/x/ch3/2.jpg',
    ]);
    expect(analysis.signals).toContain('recipe:mangathemesia');
  });

  it("the user's own rule wins over a recipe", () => {
    const document = documentOf(
      `<div id="readerarea">${page(9)}</div><section class="mine">${page(1)}${page(2)}</section>`,
    );
    const analysis = analyzePage(document, document.URL, () => 0, { content: 'section.mine' });
    expect(analysis.extraction?.pages.map((p) => p.url)).toEqual([
      'https://cdn.site.test/x/ch3/1.jpg',
      'https://cdn.site.test/x/ch3/2.jpg',
    ]);
    expect(analysis.rule).toBe('applied');
  });

  it('falls back to heuristics when the recipe finds nothing', () => {
    const document = documentOf(
      `<link rel="stylesheet" href="/wp-content/themes/madara/style.css">` +
        `<h1>Chapter 3</h1><main>${page(1)}${page(2)}${page(3)}</main>`,
    );
    const analysis = analyzePage(document, document.URL);
    expect(analysis.kind).toBe('chapter_images');
    expect(analysis.extraction?.pages).toHaveLength(3);
    expect(analysis.signals).toContain('recipe:madara');
  });

  it('can be switched off', () => {
    const document = documentOf(`<div id="readerarea">${page(1)}</div>`);
    expect(analyzePage(document, document.URL, () => 0, null, []).signals).not.toContain(
      'recipe:mangathemesia',
    );
  });
});

describe('recipe chapter lists', () => {
  it("a learned list selector that matches another page's sidebar does not make it a series page", async () => {
    const { recipeFromLearned } = await import('../../src/recipes/recipe');
    const learned = recipeFromLearned({ chapters: 'ul.chapters' });
    const items = Array.from(
      { length: 6 },
      (_, i) => `<li><a href="/manga/other-${i}/chapter-${10 + i}">Chapter ${10 + i}</a></li>`,
    ).join('');
    const home = documentOf(`<h1>Latest</h1><ul class="chapters">${items}</ul>`, 'https://site.test/');
    expect(analyzePage(home, home.URL, () => 0, null, [learned]).kind).not.toBe('title_details');

    const own = Array.from(
      { length: 6 },
      (_, i) => `<li><a href="/manga/hero/chapter-${6 - i}">Chapter ${6 - i}</a></li>`,
    ).join('');
    const series = documentOf(`<h1>Hero</h1><ul class="chapters">${own}</ul>`, 'https://site.test/manga/hero');
    const analysis = analyzePage(series, series.URL, () => 0, null, [learned]);
    expect(analysis.kind).toBe('title_details');
    expect(analysis.title?.chapters).toHaveLength(6);
  });
});
