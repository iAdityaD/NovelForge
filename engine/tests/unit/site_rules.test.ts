import { Window } from 'happy-dom';
import { describe, expect, it } from 'vitest';
import { analyzePage } from '../../src/analyze';
import { isHashedName, robustSelector } from '../../src/picker/selector';
import { matchOne, parseSiteRule } from '../../src/rules/site_rule';

function documentOf(html: string, url = 'https://read.test/manga/x/ch-5'): Document {
  const window = new Window({ url });
  window.document.write(`<!doctype html><html><head><title>Ch 5</title></head><body>${html}</body></html>`);
  return window.document as unknown as Document;
}

describe('site rule parsing', () => {
  it('keeps only usable selectors', () => {
    expect(parseSiteRule(null)).toBeNull();
    expect(parseSiteRule({ content: '' })).toBeNull();
    expect(parseSiteRule({ content: 'div.a', next: 5, prev: 'x'.repeat(600) })).toEqual({ content: 'div.a' });
  });

  it('matches exactly one element, never throws', () => {
    const document = documentOf('<p class="a"></p><p class="a"></p><div id="b"></div>');
    expect(matchOne(document, 'p.a')).toBeNull();
    expect(matchOne(document, '#b')?.id).toBe('b');
    expect(matchOne(document, '((')).toBeNull();
    expect(matchOne(document, undefined)).toBeNull();
  });
});

describe('robust selectors', () => {
  it('spots generated class names', () => {
    expect(isHashedName('css-1x2y3z')).toBe(true);
    expect(isHashedName('sc-bdVaJa')).toBe(true);
    expect(isHashedName('a1b2c3d4')).toBe(true);
    expect(isHashedName('Reader_page__x7Yq2')).toBe(true);
    expect(isHashedName('post-12345')).toBe(true);
    expect(isHashedName('reading-content')).toBe(false);
    expect(isHashedName('nav-buttons')).toBe(false);
  });

  it('prefers stable ids and classes, scoped when needed', () => {
    const document = documentOf(
      '<div id="reader"><div class="css-9f8e7d page-list"><img></div></div>' +
        '<div class="sidebar"><div class="page-list"></div></div>' +
        '<section class="chapter"><div class="pages"></div></section><aside><div class="pages"></div></aside>',
    );
    const lists = document.querySelectorAll('div.page-list');
    expect(robustSelector(document.querySelector('#reader') as Element)).toBe('#reader');
    expect(robustSelector(lists[0] as Element)).toBe('#reader div.page-list');
    const pages = document.querySelector('section div.pages') as Element;
    expect(robustSelector(pages)).toBe('section.chapter div.pages');
    for (const element of [lists[0], pages]) {
      expect(document.querySelectorAll(robustSelector(element as Element))).toHaveLength(1);
    }
  });
});

describe('analysis with a site rule', () => {
  // Small images that heuristics would not call pages.
  const html =
    '<div class="strip">' +
    Array.from({ length: 3 }, (_, i) => `<img src="https://cdn.test/p${i}.jpg" width="120" height="160">`).join('') +
    '</div><span class="fwd" onclick="go()">→</span><a class="back" href="/manga/x/ch-4">←</a>';

  it('reads the pages and navigation the user picked', () => {
    const document = documentOf(html);
    const plain = analyzePage(document, 'https://read.test/manga/x/ch-5', () => 0);
    expect(plain.extraction?.pages.length ?? 0).toBeLessThan(3);
    const ruled = analyzePage(document, 'https://read.test/manga/x/ch-5', () => 0, {
      content: 'div.strip',
      next: 'span.fwd',
      prev: 'a.back',
    });
    expect(ruled.rule).toBe('applied');
    expect(ruled.kind).toBe('chapter_images');
    expect(ruled.extraction?.pages.map((page) => page.url)).toEqual([
      'https://cdn.test/p0.jpg',
      'https://cdn.test/p1.jpg',
      'https://cdn.test/p2.jpg',
    ]);
    expect(ruled.extraction?.nav.nextClick).toBe(true);
    expect(ruled.extraction?.nav.prev?.url).toBe('https://read.test/manga/x/ch-4');
  });

  it('falls back to heuristics and says so when the rule no longer matches', () => {
    const document = documentOf(html);
    const analysis = analyzePage(document, 'https://read.test/manga/x/ch-5', () => 0, { content: '#gone' });
    expect(analysis.rule).toBe('stale');
  });
});
