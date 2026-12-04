import { describe, expect, it } from 'vitest';
import { bestSrcsetUrl, isPlaceholderUrl, resolveImageSource } from '../../src/extract/images/resolve';
import { classifyCandidates, looksLikeNumbering, type CandidateFacts } from '../../src/extract/images/filter';
import { orderPages } from '../../src/extract/images/order';
import { isStandardAdSize, looksLikeAdSignature, looksLikeChromeSignature } from '../../src/extract/images/signals';

const attrs = (entries: Record<string, string>) => new Map(Object.entries(entries));

describe('resolveImageSource', () => {
  it('prefers lazy attributes over a placeholder src or currentSrc', () => {
    expect(resolveImageSource(attrs({ src: 'loading.gif', 'data-src': 'https://c/1.jpg' }), 'https://c/dflazy.jpg').url).toBe(
      'https://c/1.jpg',
    );
  });

  it('takes the widest srcset candidate', () => {
    expect(bestSrcsetUrl('a.jpg 480w, b.jpg 1080w, c.jpg 720w')).toBe('b.jpg');
    expect(bestSrcsetUrl('a.jpg 1x, b.jpg 2x')).toBe('b.jpg');
  });

  it('falls back to src and reports pending placeholders', () => {
    expect(resolveImageSource(attrs({ src: 'https://c/1.jpg' }), '').url).toBe('https://c/1.jpg');
    expect(resolveImageSource(attrs({ src: 'https://c/img/loading.gif' }), '')).toEqual({ url: null, pending: true });
  });

  it('recognises placeholders', () => {
    expect(isPlaceholderUrl('data:image/gif;base64,R0lGOD')).toBe(true);
    expect(isPlaceholderUrl('https://x/img/spinner.svg')).toBe(true);
    expect(isPlaceholderUrl('https://x/ch1/001.jpg')).toBe(false);
  });
});

describe('signals', () => {
  it('spots ad and chrome signatures without false hits', () => {
    expect(looksLikeAdSignature('div ad-slot')).toBe(true);
    expect(looksLikeAdSignature('ins adsbygoogle')).toBe(true);
    expect(looksLikeAdSignature('div header')).toBe(false);
    expect(looksLikeAdSignature('div reading-content')).toBe(false);
    expect(looksLikeAdSignature('div shadow badge')).toBe(false);
    expect(looksLikeChromeSignature('section comments-section')).toBe(true);
    expect(looksLikeChromeSignature('div reader')).toBe(false);
  });

  it('knows standard ad sizes', () => {
    expect(isStandardAdSize(300, 250)).toBe(true);
    expect(isStandardAdSize(800, 1200)).toBe(false);
  });
});

const page = (n: number, extra: Partial<CandidateFacts> = {}): CandidateFacts => ({
  url: `https://cdn.site.test/ch1/${String(n).padStart(3, '0')}.jpg`,
  width: 800,
  height: 1200,
  alt: '',
  inAdContainer: false,
  linksElsewhere: false,
  ...extra,
});

describe('classifyCandidates', () => {
  it('drops ads between pages and keeps every page after them', () => {
    const facts = [
      page(1),
      page(2),
      { ...page(0), url: 'https://googleads.g.doubleclick.net/x.jpg', width: 728, height: 90 },
      page(3),
      { ...page(0), url: 'https://site.test/promo/a.jpg', width: 300, height: 250, inAdContainer: true },
      page(4),
      page(5),
    ];
    const decisions = classifyCandidates(facts);
    expect(decisions.map((decision) => decision.keep)).toEqual([true, true, false, true, false, true, true]);
  });

  it('keeps an "ad" from the pages\' own folder as uncertain instead of dropping it', () => {
    const decisions = classifyCandidates([page(1), page(2), page(3, { inAdContainer: true }), page(4)]);
    expect(decisions[2]).toEqual({ keep: true, uncertain: true });
  });

  it('keeps unusual images as uncertain (never lose pages)', () => {
    const odd = { ...page(0), url: 'https://other.test/x/credits.png', width: 1000, height: 400 };
    const decisions = classifyCandidates([page(1), page(2), page(3), odd]);
    expect(decisions[3]).toEqual({ keep: true, uncertain: true });
  });

  it('drops tiny images and duplicates', () => {
    const decisions = classifyCandidates([
      page(1),
      { ...page(9), url: 'https://site.test/icons/star.png', width: 16, height: 16 },
      page(2),
      { ...page(2), url: `${page(2).url}?w=400` },
    ]);
    expect(decisions[1]).toEqual({ keep: false, reason: 'tiny' });
    expect(decisions[3]).toEqual({ keep: false, reason: 'duplicate' });
  });

  it('detects page numbering', () => {
    expect(looksLikeNumbering([1, 2, 3, 4, null])).toBe(true);
    expect(looksLikeNumbering([1, 7, 30])).toBe(false);
  });
});

describe('orderPages', () => {
  const item = (url: string, explicitPage: number | null = null) => ({ url, explicitPage });

  it('keeps DOM order without evidence', () => {
    expect(orderPages([item('https://c/b.jpg'), item('https://c/a.jpg')])).toEqual([0, 1]);
  });

  it('uses explicit page numbers when complete and different', () => {
    expect(orderPages([item('https://c/x.jpg', 3), item('https://c/y.jpg', 1), item('https://c/z.jpg', 2)])).toEqual([1, 2, 0]);
  });

  it('uses file numbers naturally, never alphabetically', () => {
    const urls = ['10', '9', '8', '1', '2', '3', '4', '5', '6', '7'].map((n) => item(`https://c/p${n}.jpg`));
    expect(orderPages(urls).map((index) => urls[index]?.url)).toEqual(
      Array.from({ length: 10 }, (_, i) => `https://c/p${i + 1}.jpg`),
    );
  });

  it('ignores incomplete number sequences', () => {
    expect(orderPages([item('https://c/5.jpg'), item('https://c/1.jpg'), item('https://c/9.jpg')])).toEqual([0, 1, 2]);
  });
});
