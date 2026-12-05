import { describe, expect, it } from 'vitest';
import { pathSkeleton, scoreNavLink, type LinkFacts } from '../../src/extract/nav/navigation';
import { scoreKinds, toConfidences, topKind, type PageFeatures } from '../../src/classify/classifier';

const page = 'https://site.test/manga/hero/chapter-12';
const link = (url: string, text = '', rel = '', signature = ''): LinkFacts => ({ url, text, rel, signature });

describe('scoreNavLink', () => {
  it('scores words, rel and URL numbers', () => {
    expect(scoreNavLink(link('https://site.test/manga/hero/chapter-13', 'next chapter'), 'next', page)).toBeGreaterThanOrEqual(7);
    expect(scoreNavLink(link('https://site.test/x', '', 'next'), 'next', page)).toBe(4);
    expect(scoreNavLink(link('https://site.test/manga/hero/chapter-13', '다음화'), 'next', page)).toBeGreaterThanOrEqual(7);
  });

  it('punishes links that go the wrong way', () => {
    expect(scoreNavLink(link('https://site.test/manga/hero/chapter-11', 'next'), 'next', page)).toBeLessThan(1);
  });

  it('accepts arrow-only links when the URL agrees', () => {
    expect(scoreNavLink(link('https://site.test/manga/hero/chapter-11', '‹'), 'prev', page)).toBeGreaterThanOrEqual(4.5);
  });

  it('compares URL shapes with numbers removed', () => {
    expect(pathSkeleton('https://a.test/m/x/chapter-12')).toBe(pathSkeleton('https://a.test/m/x/chapter-13'));
  });
});

const base: PageFeatures = {
  confidentPages: 0,
  canvasPages: 0,
  urlHasChapterKeyword: false,
  hasNavigation: false,
  hasChapterSelect: false,
  titleHasChapter: false,
  mainTextLength: 0,
  mainParagraphs: 0,
  mainLinkDensity: 0,
  chapterLinkCount: 0,
  seriesChapterLinks: 0,
  linkedSeriesCount: 0,
  pageIsSeries: false,
  pageIsChapter: false,
  thumbnailLinkCount: 0,
  jsonLdTypes: [],
};

describe('classifier', () => {
  const kindOf = (features: Partial<PageFeatures>) => topKind(toConfidences(scoreKinds({ ...base, ...features })));

  it('classifies the main page kinds', () => {
    expect(kindOf({ confidentPages: 8, urlHasChapterKeyword: true, hasNavigation: true })).toBe('chapter_images');
    expect(kindOf({ mainTextLength: 4000, mainParagraphs: 20, hasNavigation: true })).toBe('chapter_text');
    expect(kindOf({ chapterLinkCount: 40, seriesChapterLinks: 40, linkedSeriesCount: 1 })).toBe('title_details');
    // A novel's series page: summary text, but its own chapters listed.
    expect(
      kindOf({
        mainTextLength: 1600,
        mainParagraphs: 9,
        hasNavigation: true,
        chapterLinkCount: 40,
        seriesChapterLinks: 40,
        linkedSeriesCount: 1,
        pageIsSeries: true,
      }),
    ).toBe('title_details');
    // A site home with "latest chapter" links of many series.
    expect(
      kindOf({ chapterLinkCount: 20, seriesChapterLinks: 2, linkedSeriesCount: 10, thumbnailLinkCount: 20 }),
    ).toBe('listing');
    expect(kindOf({ thumbnailLinkCount: 24 })).toBe('listing');
    expect(kindOf({})).toBe('other');
  });

  it('gives confidences that sum to about 1', () => {
    const confidences = toConfidences(scoreKinds({ ...base, confidentPages: 8 }));
    const total = Object.values(confidences).reduce((sum, value) => sum + value, 0);
    expect(total).toBeGreaterThan(0.97);
    expect(total).toBeLessThan(1.03);
  });
});
